# Step 1: Record a run

**Goal:** a solo running app with live pace, splits, spoken prompts and history. No server at all.

Everything from 1.1 to 1.10 is plain Dart in `app/lib/domain`. None of it needs a phone to test. Build in this order, because each class feeds the next:

location fix → filter → smoother → distance → pause → pace, splits and target alerts → recorder → screen

## 1.1 `Geo` · You

**Why:** every later calculation rests on this. Small errors here spread everywhere.

| Method | Does |
| --- | --- |
| `distanceM(a, b)` | Straight-line distance over the Earth's surface, haversine formula |
| `bearingDeg(a, b)` | Direction from a to b, from 0 up to but not including 360, 0 = north |
| `angleBetween(d1, d2)` | Smallest difference between two directions, 0 to 180 |

**Tests first**

| Test | Expect |
| --- | --- |
| Every case in `testdata/geo.json` | Distance within 0.01 m, direction within 0.1° |
| Same distance both ways, 1,000 random pairs | Equal |
| `angleBetween(350, 10)` | 20, not 340 |

**Done when** no other class in the app calculates distance itself.

## 1.2 `FixFilter` · You

**Why:** phones sometimes report a position hundreds of metres away for one second. One bad fix can wreck a run's distance.

| Method | Does |
| --- | --- |
| `accept(fix)` | Returns `accepted`, or a reason: `poorAccuracy`, `outOfOrder`, `impossibleSpeed` |
| `reset()` | Forgets the last good fix. Called after a manual pause |

**The trap:** speed is judged against the last accepted fix. If a bad fix is ever accepted, every good fix after it looks like an impossible jump, and the filter rejects everything forever. After five speed rejections in a row, accept the next fix and start fresh.

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| First fix | Accuracy 8 m | Accepted |
| Accuracy limit | 30 m, then 30.1 m | Accepted, then `poorAccuracy` |
| Impossible jump | 1 s later, 0.0009° east (100 m) | `impossibleSpeed` |
| Normal step | 1 s later, 0.00003° east (3.3 m) | Accepted |
| Time goes backwards or repeats | Same timestamp twice | `outOfOrder` |
| Slow jump is fine | 100 m after 60 s | Accepted |
| Lock-out escape | One bad accepted fix, then good fixes elsewhere | Five rejections, then accepted |
| Poor fixes don't count | Four speed rejections, one `poorAccuracy`, one speed rejection | Sixth good fix accepted |

**Done when** the reasons are counted, so a field test can report how many fixes were dropped and why.

## 1.3 `PositionSmoother` · You

**Why:** raw GPS zigzags. Smoothing makes the map line and route matching steadier. It is **not** used for distance (see 1.4).

A Kalman filter keeps a best guess and how unsure it is. Each second the uncertainty grows, because the runner may have moved. Each fix then pulls the guess towards it: strongly when the fix is accurate, weakly when it is not. Latitude and longitude can share one uncertainty value.

| Method | Does |
| --- | --- |
| `update(fix)` | Returns the smoothed position |
| `uncertaintyM` | Current uncertainty |
| `reset()` | The next fix becomes the starting guess |

One setting: how far a runner may move unpredictably in one second. Start at 3 m.

**Tests first**

| Test | Expect |
| --- | --- |
| First fix | Returned unchanged |
| 60 identical fixes | Settles on that position |
| Accurate fix (3 m) versus poor fix (30 m), same offset | The accurate one pulls much harder |
| Steady 3 m/s, 5 m accuracy, no noise | Trails the true position by about 3.7 m and never more than 5 m |
| Gap of 30 s | Uncertainty has grown, so the next fix is trusted more than usual |
| Zigzag of 5 m either side of a line | Output swings less than input |

**Done when** you can explain in two sentences why the smoothed marker trails slightly, and why that is acceptable.

## 1.4 `DistanceMeter` · You

**Why:** this is the number runners check against each other. Adding up the gaps between one-second GPS points makes a run look longer than it was, because every wobble counts as distance. Phones also report speed measured from satellite signals directly, which wobbles far less.

| Method | Does |
| --- | --- |
| `add(fix)` | Adds distance since the last fix and returns the total |
| `markPause()` / `markResume()` | Nothing is added in between |
| `totalM` | Running total |

**Rules**

1. Speed available and the gap is 5 s or less: add average speed × time.
2. No speed reading: hold an anchor point on the smoothed track, and add straight-line distance only once the runner is 20 m from it. Then move the anchor.
3. Gap over 5 s: add the straight-line distance between the positions either side.

**Tests first**

| Test | Expect |
| --- | --- |
| 600 s at a reported 3.0 m/s | 1,800 m, within 0.5 m |
| Generated run: 600 s at 3 m/s, speed noise 0.3 m/s, position noise 5 m, fixed random seed | Within 2% of 1,800 m |
| Same run with speed removed | Within 4% |
| Same run, adding up raw one-second hops | More than 5% too long. Keep this test: it records why the class exists |
| 30 s gap, positions 90 m apart | Adds 90 m |
| Paused for 5 minutes with wobbling positions | Adds 0 |
| Negative or missing speed values (some phones send -1) | Treated as no speed |

**Done when** the noisy run lives in `testdata/runs`, so Java and later steps reuse it.

## 1.5 `PauseDetector` · You

**Why:** waiting at a traffic light should not ruin your average pace.

| Method | Does |
| --- | --- |
| `add(time, speedMps)` | Returns nothing, `paused(since)` or `resumed(since)` |
| `isPaused` | |

Pause after 5 s below 0.7 m/s. Resume after 2 s above 1.2 m/s. Two different speeds stop it flickering when someone shuffles. Report the moment the change **began**, not when it was noticed.

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| Red light | 3 m/s to 100 s, 0.2 m/s from 101 s | At 106 s: `paused(since: 101)` |
| Brief slowdown | 0.5 m/s for 4 s | Nothing |
| Shuffling | Speeds between 0.7 and 1.2 while paused | Stays paused |
| Setting off | 2.5 m/s from 160 s | At 162 s: `resumed(since: 160)` |
| Turned off | Setting disabled, standing still | Never pauses |

## 1.6 `PaceWindow` and `PaceFormat` · You

| Method | Does |
| --- | --- |
| `PaceWindow.add(time, totalDistanceM)` | Records a sample and drops those over 15 s old |
| `PaceWindow.current()` | Seconds per kilometre, or nothing if under 5 s of data or slower than 0.5 m/s |
| `PaceWindow.clear()` | After a pause |
| `PaceFormat.perKm(seconds)` / `perMile(seconds)` | "5:42" |
| `PaceFormat.spoken(seconds)` | "five forty-two" |

**Tests first**

| Test | Expect |
| --- | --- |
| 15 s at 3.0 m/s | 333 s/km, shown as "5:33" |
| 3 s of data | Nothing, shown as "--:--" |
| Speed change from 3 to 4 m/s | Fully reflected 15 s later |
| 342 s/km | "5:42" and "five forty-two" |
| 300 s/km and 305 s/km spoken | "five minutes" and "five oh five" |
| 359.6 s/km | "6:00", never "5:60" |

## 1.7 `SplitTracker` · You

| Method | Does |
| --- | --- |
| `add(totalDistanceM, movingTime)` | Returns every split completed by this sample, usually none |
| `finish()` | The last, partial split |

**The trap:** a sample rarely lands exactly on 1,000 m. Work out when the line was crossed between the two samples, or every split drifts by up to a second.

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| Crossing between samples | 998 m at 341.0 s, 1,001 m at 342.0 s | Split 1 took 341.667 s |
| Second split | Continue the run | Measured from 341.667 s, not 342 s |
| Two at once | 990 m, then 2,010 m after a gap | Two splits |
| Miles | Split length 1,609.344 m | Crosses correctly |
| Partial | Finish at 3,400 m | Last split is 400 m |
| Total | Any run | Split times add up to the moving time |

## 1.8 `BandMonitor` · You

**Why:** "too slow for 20 seconds" and "heart rate too high for 15 seconds" are the same problem. Build it once and reuse it in step 5.

| Method | Does |
| --- | --- |
| `BandMonitor(low, high, hold, minGap)` | |
| `add(time, value)` | Returns nothing, `above` or `below` |

**Tests first** (hold 20 s, minimum gap 60 s)

| Test | Expect |
| --- | --- |
| Outside from 10 s onwards | Alert at 30 s, and not before |
| Still outside | Next alert at 90 s |
| Outside for 19 s, inside for 1 s, outside again | The hold starts over |
| Switches from above to below | The hold starts over |
| No value (paused or no reading) | The hold starts over |
| Exactly on the limit | Counts as inside |

**Careful:** for pace, a bigger number means slower. Translate `above` into "pick it up" in the caller, and test that translation.

## 1.9 `PromptQueue` · You

**Why:** a turn, a split and a pace alert can all arrive in the same second. Only one voice may speak, and the most urgent goes first.

| Method | Does |
| --- | --- |
| `add(prompt)` | A prompt has text, a priority, an expiry time and an optional replacement key |
| `next(now)` | Most urgent prompt that has not expired |
| `shouldInterrupt(current, incoming)` | True only when the incoming prompt is a call for help |

Priority, highest first: help, turn, quick signal, voice message, falling behind, climb, pace or zone, split.

`PromptPlayer` takes prompts from the queue and gives them to a `Speaker` interface. The real speaker lowers the music. Tests use a fake one.

**Tests first**

| Test | Expect |
| --- | --- |
| Split, then turn, both waiting | Turn first |
| Same priority | First in, first out |
| "Turn left in 50 metres" waiting 15 s | Expired, never spoken |
| Two distance updates with the same key | Only the newer is spoken |
| Help arrives during a split | The split stops |
| Turn arrives during a split | The split finishes first |
| The speaker throws an error | The next prompt still plays |

## 1.10 `RunClock` · You

**Why:** a phone can change its clock mid-run when it finds a new network. Times must never jump.

| Method | Does |
| --- | --- |
| `start()` | Notes the clock time once, then counts with a stopwatch |
| `now()` | Start time plus stopwatch time |
| `timeOf(fix)` | Current time minus the age of the fix. Never negative age |

**Tests first**

| Test | Expect |
| --- | --- |
| Phone clock jumps back an hour mid-run | `now()` keeps moving forward smoothly |
| Ten fixes delivered at once after a delay | Each keeps its own time, one second apart |

## 1.11 `RunRepository` · AI draft

**Why:** a run must survive the app being killed. Write each point as it arrives, not at the end.

| Method | Does |
| --- | --- |
| `createRun(startedAt, settings)` | Returns the run's ID |
| `appendPoint(runId, point)` | Saves one point with the next `seq` |
| `saveSplit(runId, split)` | |
| `finishRun(runId, summary)` | |
| `findUnfinished()` | A run that never finished, if any |
| `pointsOf(runId)`, `splitsOf(runId)` | In order |
| `listRuns(page)`, `deleteRun(runId)` | |

**Tests first** (in-memory database)

| Test | Expect |
| --- | --- |
| Append 3,600 points | Read back in order, `seq` 1 to 3,600 with no holes |
| Reopen the database mid-run | `findUnfinished()` returns the run and all its points |
| Delete a run | Its points and splits go too |
| Upgrade from version 1 of the tables | Old runs still open. Add this test the first time you change a table |

## 1.12 `RunRecorder` · You

**Why:** this connects everything and owns the run's state.

States: `idle`, `recording`, `autoPaused`, `manuallyPaused`, `finished`.

| Method | Does |
| --- | --- |
| `start(settings)` | Opens the run and starts listening for fixes |
| `pause()`, `resume()` | Manual pause wins over auto-pause |
| `stop()` | Finishes the last split and saves the summary |
| `snapshots` | A stream for the screen: pace, average pace, distance, moving time, state, last split |
| `restore()` | Continues an unfinished run after a restart |

Each fix goes through the chain in this file's introduction. The recorder itself contains no maths.

**Tests first** (fake location source playing recorded fixes)

| Test | Expect |
| --- | --- |
| 1,010 s at a steady 3.0 m/s | About 3,030 m, 3 splits of about 333.3 s each |
| A 60 s stop in the middle | Moving time excludes it. Average pace is unchanged |
| Manual pause, then walking | Nothing is added, and it does not resume by itself |
| Stop twice | The second call does nothing |
| Restart after 500 points | Distance, splits and moving time continue correctly |
| Average pace | Total distance over moving time, not the average of the splits |
| Target pace set, running too slowly for 20 s | One "pick it up" prompt |

**Done when** the whole chain is tested from fixes to snapshot without a phone.

## 1.13 `LocationSource` · You

| Method | Does |
| --- | --- |
| `requestPermission()` | Returns `granted`, `denied` or `deniedForever` |
| `fixes()` | A stream of fixes, about one a second |
| `stop()` | Stops the service, the session and the indicator |

Build two versions: `FakeLocationSource`, which plays a file at any speed, and the real one from your 0.4 findings.

**Tests first:** one shared set of tests that any `LocationSource` must pass: nothing arrives after `stop()`, errors arrive as stream errors, and starting twice does not double the fixes. Run it against the fake. The real one gets the field checklist.

**Done when**

- Refusing permission leads to a screen explaining what to do, not a blank map.
- The location indicator disappears within a few seconds of stopping.

## 1.14 Screens · AI draft

| Screen | Shows |
| --- | --- |
| Start | Target pace, units, auto-pause and a large start button |
| Run | Map with the line so far, current pace, average pace, distance, moving time, pause and stop |
| Summary | Map, split table and a pace chart |
| History | Past runs, newest first |

**Tests first** (widget tests)

| Test | Expect |
| --- | --- |
| Snapshot with no current pace | "--:--", never "Infinity" or "0:00" |
| Auto-paused | Clearly says so |
| Stop button | Needs a long press, so a sweaty tap cannot end a run |
| Unfinished run found on launch | Offers to continue or finish it |
| Largest system text size | Pace is still fully visible |
| Miles selected | Every number and label changes |

**Done when** the pace is readable at arm's length outdoors while running.

## Gate

Write the results in `docs/results/step-1.md`, with the phone model and date.

- [ ] One-hour run, screen locked: no gap over 5 seconds.
- [ ] Measured course, such as four laps of a running track in the inside lane: distance within 2%. Do it three times.
- [ ] Battery used in that hour is under 15%.
- [ ] Force-close the app mid-run and reopen it: the run continues.
- [ ] Airplane mode for the whole run: everything still works except the background map.
- [ ] Every split is spoken with music playing and the screen locked.
- [ ] iPhone: all of the above, or the date you will do it.
- [ ] You used it for a real run instead of Strava, and wrote down three annoyances.
