# Step 7: Process the stream

**Goal:** every point goes through Kafka, Flink spots runners falling behind, and you can replay the whole run.

Friends still get positions through Redis, so nothing here can slow the live map.

| Job | Reads | Writes | Waits for late data? |
| --- | --- | --- | --- |
| Track writer | `run-points` | `track_point` table | No. Accepts points however late |
| Group alerts | `run-points`, `run-config` | `run-events` | No. Alerts must be quick |
| Minute stats | `run-points` | `minute_stats` table | Yes. Up to 2 minutes, then corrects itself for 10 more |

**Why they differ:** a runner leaving a five-minute dead zone sends points up to five minutes old. Dropping those from the saved track would break the "no points lost" promise. Waiting for them would make alerts useless. So each job gets the rule that suits it.

## 7.1 Kafka and `KafkaPointSink` · You

**Build**

- Three brokers in Docker Compose, with the topics and settings from `contracts.md`.
- `KafkaPointSink`, implementing the `PointSink` interface from 2.11. It finishes only when Kafka confirms the write to at least two brokers.
- A setting to choose the Postgres or Kafka sink, so you can switch back.

**Tests first**

| Test | Expect |
| --- | --- |
| The full `PointSink` tests from step 2 | Pass unchanged against the new sink |
| Kafka refuses the write | No confirmation to the phone |
| One runner's points | Arrive on one partition, in order |
| Kafka down for 60 s | Live map works. Phones hold their points, then catch up |
| Every step 3 fault test | Still 0 missing |

If the old tests need changing to pass, the interface was wrong. Fix the interface.

## 7.2 Flink project and `TrackWriterJob` · You

**Build:** `stream-jobs`, a jar containing your code but not Flink itself, and a small local Flink cluster in Compose.

| Part | Does |
| --- | --- |
| `RunnerPoint` | The Kafka message as a Java type |
| `RunnerPointReader` | Bytes to `RunnerPoint`. Broken messages go to a counted reject list and never stop the job |
| `TrackWriterJob.build(env, config)` | Kafka to Postgres, skipping rows that already exist |

**Tests first**

| Test | Expect |
| --- | --- |
| `RunnerPoint` uses Flink's fast built-in format | Flink's own check passes. The slow fallback hurts under load and hides mistakes |
| 1,000 points in random order with 20% repeats | 1,000 rows |
| Points 40 minutes late | Stored |
| A broken message in the middle | Counted, and the rest continue |
| Job killed mid-stream and restarted | Nothing missing, nothing extra |

**Say it precisely:** Flink may write a row twice after a restart, but the table's key makes the second write do nothing. The result is right even though delivery is "at least once". Interviewers probe this.

## 7.3 `FellBehindDetector` · You

**Why:** this is the feature the app exists for. Build it as a plain class in `server/common` with no Flink in sight, so it can be tested in milliseconds.

| Method | Does |
| --- | --- |
| `configure(settings, routeLine)` | Values from the host, and the route if there is one |
| `onPoint(point)` | Returns any events: `FELL_BEHIND` or `CAUGHT_UP` |
| `onMemberLeft(userId)` | Forgets that runner |

**How to measure the gap**

- **With a route:** distance along the route to the next runner ahead, using `RouteProgress` from step 4.
- **Without one:** straight-line distance to the nearest other runner. Straight-line distance cannot tell ahead from behind, so only the one who has run **less** distance counts as behind.

**How it decides:** over 150 m starts a countdown. Still over after 20 s gives `FELL_BEHIND`, once. Under 100 m gives `CAUGHT_UP` and allows a new alert. Time comes from the points, not the server's clock. Ignore any runner whose latest point is over 30 s behind the group's newest, because that is lost signal, not slow running.

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| Slow drift, on a route | Alex 3 m/s, Sam 2 m/s, same start. The gap in metres equals the time in seconds | Over the limit at 151 s, `FELL_BEHIND` for Sam at 171 s |
| Brief gap | 160 m for 19 s, then 140 m | Nothing |
| Stays behind | Another 5 minutes | No second alert |
| Catches up | Gap falls to 99 m | `CAUGHT_UP` |
| Hovering | Gap swings between 110 and 160 m | One alert |
| Two drop back together | Both 300 m back, side by side | One alert naming the front one of the pair. Text says "Sam and 1 other" |
| Someone races ahead, no route | One runner 200 m in front of three | No alert for the fast one |
| Two runners, no route | 200 m apart | Alert only for the one with less distance |
| Out-and-back route | Alex heading home passes Sam still going out | Gap follows the route, not the 5 m between them |
| Signal lost | Sam's points stop | No `FELL_BEHIND` |
| Backfill | 300 old points from Sam arrive at once | No false alert from history |
| Host changes 150 to 300 m | Mid-countdown | New value applies |
| Same points twice | | Same events, same event IDs |

**Known limit without a route:** if two runners fall back together, each is the other's nearest runner, so nobody is flagged. Write this down instead of hiding it.

**Event ID:** build it from the run, runner, type and the time the countdown started. Repeats then collapse into one.

## 7.4 `GroupAlertFunction` · You

**Why:** Flink's part is to keep one detector's memory per run and hand it points. Keep it thin.

| Part | Does |
| --- | --- |
| Points in | Runs `FellBehindDetector` and the Java `OffRouteDetector` |
| Config in | Updates the settings and route for that run |
| Memory | Latest point and countdown per runner, deleted 24 hours after the last point |

**Tests first** (Flink's test harness)

| Test | Expect |
| --- | --- |
| Points arrive before the config | Works without a route, then uses it once it arrives |
| Two runs mixed together | Never affect each other |
| Restart from a checkpoint during a countdown | Alert fires on time, not 20 s late |
| 24 hours of silence | Memory is empty |
| Out-of-order points | An older point never replaces a newer one |

## 7.5 Going offline and coming back · You

`ConnectionLossFunction` gives `WENT_OFFLINE` after 30 s of real time without a point, and `BACK_ONLINE` when a point arrives. This one uses the server's clock, because silence has no timestamp.

**Tests first**

| Test | Expect |
| --- | --- |
| 29 s and 31 s of silence | Nothing, then one event |
| Runner finishes or leaves | No event |
| Long backfill arrives | One `BACK_ONLINE` |
| Whole job restarts after 5 minutes | Does not declare everyone offline |

## 7.6 `MinuteStatsJob` · You

**Why:** this is the textbook use of event time: group by when something happened, not when it arrived.

One-minute groups per runner by capture time, waiting 2 minutes for stragglers and accepting corrections for 10 more. Anything later goes to `run-points-late`.

**`StatsRebuilder`** recalculates a run's stats from the database when `RunCompleteness` says it is complete, which covers the very late ones.

**Tests first**

| Test | Expect |
| --- | --- |
| 60 points at 3.0 m/s | One row: average 3.0 m/s, 60 points |
| Point at exactly 10:01:00.000 | Counts in the 10:01 minute |
| Arrives 90 s late | Included the first time |
| Arrives 5 minutes late | The row is corrected |
| Arrives 20 minutes late | Goes to the late topic. Correct after `StatsRebuilder` |
| One run goes quiet | Other runs' stats still appear |
| Property: any arrival order, then a rebuild | The same final stats |

## 7.7 `RunConfigPublisher` · You

| Method | Does |
| --- | --- |
| `publish(runId)` | Sends the route line and alert settings to `run-config` |

Called after the database change is committed, on start and whenever the host edits.

**The trap:** the database can commit and the server die before Kafka hears about it. A periodic job re-sends the config for active runs every minute, which is simple and enough here. Note the fuller answer, a transactional outbox, as the alternative you rejected.

**Tests first**

| Test | Expect |
| --- | --- |
| Database change rolls back | Nothing published |
| Kafka down during the change | Settings arrive within a minute of its return |
| Run ends | Config removed |

## 7.8 `RunEventRelay` and group alerts on the phone · You

Reads `run-events`, saves each to `run_event`, and shares it on the run's live channel.

**Tests first**

| Test | Expect |
| --- | --- |
| Same event twice | Stored once, spoken once |
| Event over 60 s old | Stored for replay, not spoken |
| Sam falls behind | Others hear "Sam is 160 metres back". Sam hears "You're 160 metres behind" |
| Tap the alert | Opens **Guide me** to Sam |
| Database briefly down | Tries again, nothing lost |
| Relay restarts | Continues where it stopped |

## 7.9 `ReplayAssembler` · You

| Method | Does |
| --- | --- |
| `assemble(runId, viewerId)` | Everyone's track and events on one timeline |

Send one point every 2 s, plus the first and last. Mark holes over 10 s as "no data" instead of drawing a confident line through them.

**Tests first**

| Test | Expect |
| --- | --- |
| Someone outside the run asks | `NOT_MEMBER` |
| Run with a five-minute dead zone, fully uploaded | No hole. Events still show when signal was lost |
| Someone still uploading | Marked "Sam's track is incomplete" |
| Heart rate not shared | Missing from the reply |
| Five runners, two hours | Under 1 second and under 1 MB compressed |
| Runner who joined late | Appears at their start, not at the beginning |

## 7.10 `ReplayController` and replay screen · You (controller), AI draft (screen)

| Method | Does |
| --- | --- |
| `positionsAt(time)` | Everyone's place, filled in between points |
| `play()`, `pause()`, `seek(time)`, `setSpeed(1 to 60)` | |
| `nextEvent()` | Jumps to the next marker on the timeline |

**Tests first**

| Test | Expect |
| --- | --- |
| Halfway between two points | Halfway between the two places |
| Inside a hole | No position, shown faded |
| Before a late joiner's start | Not shown |
| Speed 60 for 10 s | 10 minutes of run |
| Seek while playing | No jump back |
| Five runners at 60 times speed on a mid-range phone | Smooth |

## 7.11 Stats on the phone · AI draft

Pace and heart rate by minute, for you and for friends who share. Each phone's own summary from step 1 stays the main one.

**Done when** the server's average pace agrees with the phone's to within 2%.

## 7.12 Kill a broker · You

**Build:** a script that starts simulated runners, kills one of the three Kafka brokers halfway through, brings it back, and then runs `RunCompleteness`.

| Scenario | Expect |
| --- | --- |
| Kill a broker that is not in charge of the partitions | 0 missing |
| Kill the one that is | 0 missing. Record how long confirmations paused |
| Kill two | Confirmations stop, live map continues, 0 missing after they return |
| Kill Flink's worker | 0 missing. Record the recovery time |

**Done when** the results are in `docs/results/broker-failure.md`, with the numbers and a graph.

## Gate

- [ ] Real run: a friend deliberately drops back, and everyone hears it within 30 seconds of the gap passing 150 m.
- [ ] No false alerts during a normal run together, including at traffic lights.
- [ ] A killed broker loses nothing, three times in a row.
- [ ] You replay the run with the group and everyone's position looks right.
- [ ] Switching back to the Postgres sink still works.
- [ ] You can explain why three jobs treat late data in three different ways.
