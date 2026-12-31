# Step 3: Survive bad signal

**Goal:** five minutes in a tunnel loses nothing, and friends see you again within seconds of coming out.

This is the best interview material in the project. Write all of it yourself.

**The promise:** a point leaves the phone's storage only after the server confirms it is stored. Every part may fail at any moment. The worst outcome allowed is sending something twice.

## 3.1 `PointOutbox` · You

**Why:** the phone's database is the source of truth until the server confirms.

| Method | Does |
| --- | --- |
| `nextBatch(maxSize)` | The oldest unconfirmed points with no holes between them, up to `maxSize` |
| `newestUnconfirmed()` | The latest point, so friends can see it first |
| `confirm(fromSeq, toSeq)` | Marks exactly that range |
| `pendingCount()` | For the screen: "312 points waiting" |
| `inFlight(from, to)` / `releaseInFlight()` | Stops a batch being sent twice on one connection. Released on disconnect |

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| Simple batch | 1 to 300 waiting, maximum 200 | 1 to 200 |
| Hole | 1 to 10 confirmed, 11 to 300 waiting, 301 confirmed | 11 to 210, then 211 to 300 |
| Newest first | 1 to 300 waiting | `newestUnconfirmed()` is 300, and confirming it leaves 1 to 299 |
| Repeated confirmation | `confirm(1, 200)` twice | No change the second time |
| Confirmation for points never sent | `confirm(900, 950)` | Ignored and logged |
| App killed with points in flight | Reopen | They are waiting again |
| Clean-up | Run finished and all confirmed | Points stay for history, only the waiting list is empty |

## 3.2 `ReconnectPolicy` · You

**Why:** if a server restarts and every phone retries at the same second, it falls over again. Random waits spread them out.

| Method | Does |
| --- | --- |
| `nextDelay()` | Random time between 0 and the smaller of 30 s and 1 s × 2^attempts |
| `reset()` | After a connection has lasted 10 s, not the moment it opens |

**Tests first** (random source passed in)

| Test | Expect |
| --- | --- |
| Attempts 0 to 6 | Upper limits of 1, 2, 4, 8, 16, 30 and 30 s |
| 1,000 delays at the same attempt | Spread across the whole range |
| Connects, then drops after 1 s, repeatedly | Waits keep growing |
| Phone regains network | Tries at once |

## 3.3 `LiveConnection` · You

**Why:** without a clear state machine, reconnect code turns into flags and bugs.

States: `disconnected`, `connecting`, `greeting` (waiting for `welcome`), `live`, `waiting` (before the next try), `stopped`.

| Method | Does |
| --- | --- |
| `start(runId)` / `stop()` | |
| `onOpen`, `onMessage`, `onClosed(code)`, `onNetworkChanged` | Events from outside |
| `state` | A stream for the screen |

After `welcome`: send the newest point alone, then everything waiting, oldest first, one batch at a time. Send the next batch only after the last is confirmed.

A connection can be dead without closing. If nothing arrives for 15 s despite pings, treat it as closed.

**Tests first**

| Test | Expect |
| --- | --- |
| Drop during any state | Ends in `waiting`, then tries again |
| 4401 | Refreshes the token, then connects |
| 4403, 4404, 4409 | `stopped`, with a message for the runner and no retry |
| 300 points waiting on reconnect | Sends 300 alone, then 1 to 200, then 201 to 299 |
| New points while catching up | Sent straight away, not after the backlog |
| Silent connection for 15 s | Reconnects |
| `stop()` while connecting | Stays stopped when the late connection opens |
| Two network changes at once | One connection |

## 3.4 `TimeSync` · You

**Why:** if one phone's clock is 40 seconds off, replay and latency numbers are nonsense.

The phone notes `t0` and asks. The server notes arrival `t1` and reply `t2`. The phone notes `t3`.

- Offset = ((t1 − t0) + (t2 − t3)) ÷ 2
- Round trip = (t3 − t0) − (t2 − t1)

Ask five times and trust the answer with the shortest round trip, since it had the least room for error. Repeat every 5 minutes.

| Method | Does |
| --- | --- |
| `addSample(t0, t1, t2, t3)` | |
| `offset()` | From the best recent sample, or nothing yet |
| `errorBound()` | Half the best round trip |
| `toServerTime(localTime)` | |

**Tests first**

| Test | Expect |
| --- | --- |
| t0 1000, t1 6050, t2 6052, t3 1102 | Offset 5,000 ms, round trip 100 ms |
| Five samples, one slow and lopsided | The slow one is ignored |
| Server clock behind the phone | Negative offset works |
| No answer yet | Points are sent uncorrected |
| Correction changes between retries | The point is still stored once. This is why the key avoids `captured_at` |
| Server sends `BAD_TIME` | Syncs again, then resends the same points |

## 3.5 Server: storing safely · You

**Build:** make `PostgresPointSink` insert in batches and skip rows that already exist.

**Tests first**

| Test | Expect |
| --- | --- |
| Batch of 200 with 50 already stored | 150 new rows, all 200 confirmed |
| Same batch from two connections at once | 200 rows |
| Database stops halfway through a batch | None stored, none confirmed, and a retry works |
| Property: any mix of repeats, reordering and splits of 1 to 1,000 | Exactly 1,000 rows |

The last one is the most valuable test in the project. Generate hundreds of random orders.

## 3.6 Reinstalling and second phones · You

**Why:** if someone reinstalls the app mid-run, a fresh `seq` of 1 would look like a duplicate and be thrown away.

**Build:** `welcome` carries `nextSeq`, one more than the highest stored. The phone uses the larger of that and its own next number.

**Tests first**

| Test | Expect |
| --- | --- |
| Reinstall after 500 points | Continues at 501 |
| Normal reconnect with 300 waiting | Keeps its own numbers |
| Second phone joins as the same runner | The first is closed with 4409 and says why |

## 3.7 Late points and the live marker · You

**Tests first**

| Test | Expect |
| --- | --- |
| Newest point, then 299 older ones | Marker jumps once and never moves back |
| `/track` after catching up | All points in `seq` order |
| Friend's phone during a five-minute backfill | Receives at most a couple of updates |

## 3.8 `OutgoingQueue` · You

**Why:** one friend on a terrible connection must not slow the server or use up its memory. An old position is worthless once a newer one exists, so replace it rather than queueing it.

| Method | Does |
| --- | --- |
| `offerPosition(userId, message)` | Replaces any waiting position for that runner |
| `offerImportant(message)` | Signals, confirmations, events. Never replaced |
| `offerVoice(chunk)` | Added in step 6. Dropped when old |
| `take()` | Important first, then voice, then positions |
| `isHopeless()` | True after 1,000 important messages or 30 s without progress. Close the connection |

Each connection has its own queue and its own virtual thread for sending.

**Tests first**

| Test | Expect |
| --- | --- |
| Friend stalls for 60 s with four others moving | At most four positions waiting |
| Signal behind 50 positions | Sent first |
| One stalled phone among five | The other four see no delay |
| Stalled for 30 s | Closed, and it reconnects normally |
| Many threads adding, one taking | Nothing important lost or repeated |

## 3.9 Finishing with points still waiting · You

**Why:** the run may end while someone is still in the tunnel.

**App:** after the run, connect in `UPLOAD_ONLY` mode until nothing is waiting, then call `/finish` with the last `seq` and splits. Try again on the next launch, for up to 24 hours.

**Server: `RunCompleteness`**

| Method | Does |
| --- | --- |
| `recordFinish(runId, userId, lastSeq, splits)` | Safe to repeat |
| `check(runId)` | For each runner: expected, stored and missing |

**Tests first**

| Test | Expect |
| --- | --- |
| 300 waiting when the run ends | Uploaded afterwards, nobody sees live movement |
| App killed during that upload | Continues on the next launch |
| All stored | Missing 0, complete |
| Finish arrives before the last points | Incomplete, then complete |
| A runner who never reports back | Marked incomplete after 24 hours, not forever pending |

`missing = 0` is how you prove "no points lost" with a number.

## 3.10 Break it on purpose · You

**Build:** tests that put Toxiproxy between a simulated phone and the real gateway, then check `RunCompleteness`.

| Scenario | Expect |
| --- | --- |
| Connection cut for 5 minutes (sped up) | 0 missing |
| Cut after the server stores but before the confirmation arrives | 0 missing, 0 extra |
| 2 s delay each way, 20% of connections cut at random | 0 missing |
| Gateway restarted mid-run | 0 missing |
| Redis emptied mid-run | 0 missing |
| Postgres down for 60 s | 0 missing, live map still works |
| All of these at random for 10 minutes | 0 missing, 0 extra |

**Done when** the random scenario passes 20 times in a row and prints its random seed when it fails, so that you can replay the failure.

## Gate

- [ ] Real run, airplane mode for 5 minutes: 0 missing on the completeness check.
- [ ] Back online: friends see you move within 5 seconds.
- [ ] End the run while one phone is offline, then reconnect it: 0 missing.
- [ ] Set one phone's clock 3 minutes wrong: its track still lines up with the others.
- [ ] Battery stays under 15% an hour, including the dead zone.
- [ ] You can draw this whole flow from memory and say what happens when any arrow fails.
