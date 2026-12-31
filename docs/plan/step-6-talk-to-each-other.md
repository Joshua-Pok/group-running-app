# Step 6: Talk to each other

**Goal:** hold a button, speak, and the group hears you in under a second, with music lowered and locked screens no obstacle.

**How it works:** the phone cuts your voice into 100 ms chunks and sends each over the existing live connection as you speak. The gateway passes them on through Redis. Friends' phones hold about 300 ms before playing, so small network hiccups are not heard.

**Where the second goes** (a plan to check against, not a measurement)

| Part | Budget |
| --- | --- |
| Collecting one chunk | 100 ms |
| Phone to gateway to phone | 300 ms |
| Buffer before playing | 300 ms |
| Phone audio systems | 200 ms |

Bluetooth earbuds add their own delay on top. Measure with and without them.

## 6.1 Spike: can the phones do this? · You

Throwaway code. Answer each question on Android and iPhone before building anything.

1. Can you record from the phone's own microphone while Bluetooth earbuds keep playing music in good quality? If not, what happens to the music, and for how long after?
2. Does incoming voice play with the screen locked, and does the music come back afterwards?
3. Which package gives you raw 20 ms Opus packets both ways? Prefer one that is maintained and has a licence you can accept.
4. What happens when a phone call arrives while you are talking?

**Done when** a decision note answers all four, naming the package and the microphone choice.

If question 3 has no good answer in Flutter, write a small native part for each platform behind the interfaces in 6.8.

## 6.2 `VoiceChunk` · You, in Dart and Java

| Method | Does |
| --- | --- |
| `encode(talkId, number, packets)` | Bytes in the layout from `contracts.md` |
| `decode(bytes)` | A chunk, or nothing if invalid |
| `header(bytes)` | Version, talk ID and number only. The server never needs to look at the audio |

**Tests first**

| Test | Expect |
| --- | --- |
| Shared example file | Same bytes in both languages |
| Cut short, wrong version, packet longer than the message | Nothing, no crash |
| Five empty packets | Valid |

## 6.3 `TalkFloor` · You

**Why:** only one person may talk at a time, across several servers, even if a phone vanishes mid-sentence. This is a distributed lock with an expiry, a classic interview topic.

| Method | Does |
| --- | --- |
| `request(runId, userId, talkId)` | Granted, or denied with who is talking |
| `renew(runId, talkId)` | Extends the 3 s lease. Called at most once a second as chunks arrive |
| `release(runId, talkId)` | Only if this talk still holds it |
| `holder(runId)` | |

**The trap:** releasing without checking. If Sam's lease expired and Alex now holds the floor, Sam's late release must not cut Alex off. Compare and delete in one action inside Redis.

**Tests first**

| Test | Expect |
| --- | --- |
| Five requests at once on two servers | Exactly one granted. Run it 100 times |
| Same talk asks twice | Granted both times |
| Speaker's phone dies | Free after 3 s, and everyone gets `talkEnded` with reason `LOST` |
| Late release after someone else takes over | No effect |
| Talking for 30 s | Cut off by the server's clock, reason `TOO_LONG` |
| Redis restarts mid-talk | The talk ends cleanly and the next one works |
| Runner leaves or is removed while talking | Floor is freed at once |

## 6.4 `VoiceRelay` · You

| Method | Does |
| --- | --- |
| `onChunk(connection, bytes)` | Checks the sender holds the floor, then shares and stores the chunk |
| `onEnd(connection, talkId, lastChunk)` | Frees the floor and tells everyone |
| `catchUp(connection)` | For someone who just reconnected |

Limits: 1,000 bytes a chunk, 12 chunks a second.

**Tests first**

| Test | Expect |
| --- | --- |
| Chunks from someone without the floor | Dropped and counted |
| Speaker | Never hears themselves |
| Chunk that is too big or too fast | Dropped. Repeated abuse closes the connection |
| Two runs talking at once | No crossover |
| Three phones on two servers | Both listeners get every chunk in order |
| After 10 minutes | Voice is gone from Redis |
| Postgres, Kafka and log output | Never contain voice |
| Redis settings | Saving to disk is off |

## 6.5 Voice in `OutgoingQueue` · You

**Why:** voice is late or useless. On a bad connection, drop old voice rather than delaying positions and calls for help.

**Tests first**

| Test | Expect |
| --- | --- |
| Slow listener | Voice older than 3 s is dropped, and at most 30 chunks wait |
| Help signal while voice is waiting | Help goes first |
| Position updates during a 30 s talk | Still arrive every second on a healthy connection |
| One slow listener | Others hear no difference |

## 6.6 `TalkCatchUp` · You

On reconnecting, send talks started in the last 2 minutes that this runner has not finished hearing. For older ones up to 10 minutes, send `talkMissed`.

**Tests first**

| Test | Expect |
| --- | --- |
| Offline for 60 s, missed one talk | Plays after reconnecting |
| Offline for 5 minutes, missed one early on | "You missed a message from Alex" |
| Missed three in the last 2 minutes | Play in order, each with the speaker's name |
| Dropped halfway through a talk | Plays from the start |
| Already heard | Not repeated |
| Someone is talking live right now | Live first, then the missed ones |

## 6.7 `TalkController` · You

States: `idle`, `asking`, `talking`, `ending`, `blocked` (someone else is talking).

| Method | Does |
| --- | --- |
| `press()` / `release()` | |
| `onGranted`, `onDenied`, `onEnded`, `onDisconnected` | |
| `state` | A stream for the button |

Beep when granted, then record.

**Tests first**

| Test | Expect |
| --- | --- |
| Press, then granted | Beep, then recording starts |
| Released before the answer | Nothing recorded. If permission then arrives, it is given back at once |
| Denied | Button shows "Alex is talking" and buzzes |
| No connection | "No signal". Offers "wait for me" instead |
| Connection drops while talking | Recording stops and the runner is told |
| 25 s of talking | A warning buzz. Stops at 30 s |
| Phone call arrives | Stops cleanly |
| Microphone permission refused | Explains it. Listening still works |
| Button held in a pocket for 30 s with no speech | Ends normally. Watch for this in the field test |

## 6.8 Audio parts · AI draft

- **`VoiceCapture`**: `start()`, `stop()` and a stream of five-packet groups.
- **`VoicePlayer`**: `begin(talkId)`, `add(packets)`, `playSilence()`, `end()`.

Use fakes for every other test in this step.

**Done when** each passes on both phones, with wired, Bluetooth and no headphones.

## 6.9 `JitterBuffer` · You

**Why:** chunks leave evenly spaced but arrive in bursts. Playing them on arrival sounds broken.

| Method | Does |
| --- | --- |
| `add(chunk)` | |
| `tick()` | Every 100 ms: returns the next chunk, silence, or "still filling" |
| `markLast(number)` | |

Start after 3 chunks. If it runs dry, fill to 3 again.

**Tests first**

| Test | Expect |
| --- | --- |
| Chunks 0, 1, 2 | Starts at the third |
| Order 0, 2, 1, 3 | Plays 0, 1, 2, 3 |
| Chunk 4 never comes | 100 ms of silence, then 5 |
| Chunk 4 arrives after its turn | Dropped |
| One-chunk message | Plays, instead of waiting for three |
| Runs dry for 500 ms | Silence, refills, continues with nothing lost |
| 20 chunks arrive together | Waiting shrinks back to 5 or fewer by skipping silence, not words |

## 6.10 Voice and other prompts · You

**Tests first**

| Test | Expect |
| --- | --- |
| "Turn left now" during a voice message | The turn plays on top, briefly lowering the voice |
| Split during a voice message | Waits until it ends, or expires |
| Help during a voice message | The voice stops and help plays |
| Voice arrives during a split | The split finishes first and the buffer holds the voice |
| Two talks back to back | Music stays low between them instead of jumping up and down |
| Muted by the runner | Voice is silent. Help still plays |

`PromptQueue` from step 1 needs one addition: a live voice message counts as "speaking" for its whole length. Write that test there.

## Gate

- [ ] Three phones, including an iPhone if you have one, hold a conversation during a real 30-minute run with music playing and screens locked.
- [ ] Voice delay: put two phones side by side and record both with a third device while clapping near one. Under 1 second in at least 19 of 20 claps, without Bluetooth earbuds. Note the figure with earbuds too.
- [ ] Two people press at the same moment, ten times: one always wins, and the other sees who.
- [ ] Walk into a dead zone mid-sentence: others hear it stop within about 3 seconds, and someone else can talk.
- [ ] Positions keep updating every second during a 30 s talk.
- [ ] Words are understandable while running outdoors in wind. If not, test holding the phone closer before blaming the code.
- [ ] Battery stays under 15% an hour with ten short messages.
