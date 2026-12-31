# Step 2: See each other

**Goal:** friends join with a code, see each other move on one map, and send quick signals.

This is the first server code. Tasks 2.1 to 2.13 are the server, 2.14 to 2.17 the app, 2.18 hosting. Read `contracts.md` first.

**How a position travels:** phone → live gateway → Redis → every gateway with a member of that run → friends' phones. In this step the gateway also saves points straight to Postgres. Step 7 swaps that part for Kafka without touching anything else.

## 2.1 Database and local stack · AI draft

**Build**

- `infra/compose.yaml` with Postgres (TimescaleDB and PostGIS), Redis and Caddy as the front door. Caddy sends `/api` to `app-api` and `/live` to `live-gateway`.
- Flyway migrations for every step 2 table in `contracts.md`.
- Health checks on both services that fail when Postgres or Redis is down.

**Tests first**

| Test | Expect |
| --- | --- |
| Migrations run on an empty database | Success, and both extensions are loaded |
| Insert the same run, user and `seq` twice with different `captured_at` | The second insert does nothing |
| Two runs that have not ended with the same join code | Refused by the database |
| An ended run's code used again | Allowed |

**Done when** one command starts everything and one deletes it all, including data.

## 2.2 Accounts · You (logic), AI draft (controllers)

**Why:** Tailscale Funnel puts the server on the public internet. An invite code keeps strangers from registering.

**`AuthService`**

| Method | Does |
| --- | --- |
| `register(email, password, name, inviteCode)` | Creates the account. Password at least 12 characters |
| `login(email, password)` | Returns a token pair |
| `refresh(refreshToken)` | Returns a new pair and retires the old token |
| `logout(refreshToken)` | Cancels that login on that phone |

**`TokenIssuer`**

| Method | Does |
| --- | --- |
| `accessToken(userId)` | Signed token lasting 15 minutes, signed with a private key only `app-api` holds. The gateway gets the public key |
| `newRefreshToken()` | Random value lasting 30 days. Only its hash is stored |

**The interesting rule:** each refresh token works once. If a used one appears again, someone copied it, so cancel every token descended from that login.

**Tests first**

| Test | Expect |
| --- | --- |
| Register without the invite code | `INVITE_REQUIRED` |
| Same email in different capitals | Refused |
| Wrong password, and unknown email | The same `BAD_CREDENTIALS` answer, taking about the same time |
| Refresh once | New pair works |
| Refresh with the old token | Refused, and the new pair stops working too |
| Expired access token, or one signed by another key | 401 |
| Ten failed logins in ten minutes | `TOO_MANY_ATTEMPTS` |
| Search the logs after a login | No password or token appears |

## 2.3 `JoinCodeGenerator` · You

| Method | Does |
| --- | --- |
| `next()` | Six characters from a secure random source, leaving out 0, O, 1, I and L |

That leaves 31 characters, so 887,503,681 possible codes. Combined with 2.5, guessing is hopeless.

**Tests first**

| Test | Expect |
| --- | --- |
| 10,000 codes | Right length, allowed characters only |
| 100,000 codes | Every allowed character appears in every position |

## 2.4 `RunService` · You

| Method | Does |
| --- | --- |
| `create(hostId, settings)` | Run in the lobby. The host is the first member. Tries a new code if one is taken |
| `join(userId, code)` | Adds a member. Joining again returns the same membership |
| `start(hostId, runId)` | Sets `started_at` from the server's clock |
| `leave(userId, runId)` | Host leaving passes the role to the longest-standing member |
| `remove(hostId, runId, userId)` | That runner cannot rejoin |
| `end(hostId, runId)` | Marks it ended and cancels the code |
| `updateSettings(hostId, runId, settings)` | Falling-behind values and the route |

**The trap:** two people taking the last place at the same moment. Counting members and then inserting is two actions, and both people can pass the count. Lock the run's row first.

**Tests first**

| Test | Expect |
| --- | --- |
| Ten people join at once, host already in | Exactly four succeed, six get `RUN_FULL`. Run it 50 times |
| Join twice | One membership |
| Removed runner tries again | `CODE_NOT_FOUND`, so they learn nothing |
| Join after the start | Allowed while there is room |
| Join after the end | `CODE_NOT_FOUND` |
| A member who is not the host ends the run | `NOT_HOST` |
| The host leaves | The next member becomes host |
| The last member leaves | The run ends |
| `created`, `start`, `end` out of order | Refused |

**Done when** the join test uses the real database, because a mock cannot show a race.

## 2.5 `Throttle` · You

| Method | Does |
| --- | --- |
| `tryAcquire(name, who, limit, window)` | Returns allowed, or how long to wait |

Counts in Redis so the limit holds across several servers. Counting and setting the expiry must happen as one action. If they are separate and the server dies in between, someone is locked out forever.

**Tests first**

| Test | Expect |
| --- | --- |
| 10 allowed a minute | The 11th is refused with a wait time |
| After the window | Allowed again |
| 100 at once, limit 10 | Exactly 10 allowed |
| Every counter | Has an expiry |
| Redis is down | Login and join are refused rather than unlimited. Note the decision |

Use it on login, join (10 a minute per user) and later directions.

## 2.6 Messages · You

**Why:** the phone, gateway and later Flink all read these.

**Build** in `server/common`: one Java record per message in `contracts.md`, grouped under two sealed interfaces, `ClientMessage` and `ServerMessage`. Sealed means the compiler tells you when a new message type is not handled.

**`MessageCodec`**

| Method | Does |
| --- | --- |
| `parse(text)` | Returns a `ClientMessage`, or an unknown-type result. Never throws on bad input from a phone |
| `write(message)` | JSON text |

**Tests first**

| Test | Expect |
| --- | --- |
| Every file in `testdata/messages` | Reads and writes back the same. The Dart side runs the same files |
| Unknown type | Ignored and counted |
| Unknown extra field | Ignored |
| Broken JSON, empty text, 1 MB of text | A clean error, and the connection survives or closes politely |
| Missing `heartRate` | Stays missing, not zero |

## 2.7 `LiveHandshake` · You

**Why:** this is the privacy gate. Someone who gets past it sees where people are.

| Method | Does |
| --- | --- |
| `authorise(headers, runId)` | Returns the runner, the run and the mode, or a refusal |

| Situation | Result |
| --- | --- |
| Valid token, current member, run active or in the lobby | `LIVE` |
| Left the run, or the run ended, less than 24 hours ago | `UPLOAD_ONLY`: may send their own waiting points, sees nobody |
| Never a member, or removed by the host | Refused |

Accept the connection and then close it with one of the codes in `contracts.md`. Many phone WebSocket libraries hide the reason when the connection is refused outright, and the phone needs the reason to decide whether to retry.

**Tests first**

| Test | Expect |
| --- | --- |
| No token, expired token | 4401 |
| Valid user, not a member | 4403 |
| Removed member | 4403 |
| Left the run 5 minutes ago | `UPLOAD_ONLY`, and no `welcome` positions |
| Run in the lobby | Accepted, but points are refused until the start |
| Ended 1 hour ago | `UPLOAD_ONLY` |
| Ended 25 hours ago | 4410 |
| Token in the web address | Refused |

## 2.8 `ConnectionRegistry` · You

| Method | Does |
| --- | --- |
| `add(connection)` | Returns the same runner's previous connection, if any, so it can be closed |
| `remove(connection)` | Only if it is still the current one |
| `inRun(runId)` | Connections on this server for that run |
| `isFirst(runId)` / `isLast(runId)` | Tells `RunChannel` when to subscribe |

**The trap:** a phone reconnects before the server notices the old connection died. The old one's late clean-up must not remove the new one.

**Tests first**

| Test | Expect |
| --- | --- |
| Same runner connects again | The old connection is returned and closed with 4409 |
| Old connection's clean-up runs after the new one joins | The new one stays |
| 1,000 threads adding and removing | Ends empty, with no errors |

## 2.9 `LivePositionStore` · You

| Method | Does |
| --- | --- |
| `updateIfNewer(runId, userId, point)` | Saves only if `seq` is higher than what is there. Returns whether it saved |
| `all(runId)` | Newest position of each runner |

The check and the save must be one action inside Redis, using a small Lua script. Otherwise two servers can overwrite a newer position with an older one.

**Tests first**

| Test | Expect |
| --- | --- |
| `seq` 10, then 9 | 9 is refused |
| Same `seq` twice | Second is refused |
| 1 to 1,000 sent from 20 threads in random order | 1,000 remains |
| New position | Expiry is set |

## 2.10 `RunChannel` · You

| Method | Does |
| --- | --- |
| `publish(runId, message)` | Sends to every gateway |
| `subscribe(runId, handler)` / `unsubscribe(runId)` | Once per run per server, however many runners |

**Tests first** (two gateways in one test)

| Test | Expect |
| --- | --- |
| Sam on server A, Alex on server B | Alex sees Sam move |
| Runners in different runs | Never see each other |
| Last runner leaves | The server unsubscribes |
| Redis restarts | Subscriptions come back without restarting the gateway |

## 2.11 Taking in points · You

**`PointValidator`** checks a batch: 1 to 200 points, consecutive `seq`, sensible values, and not more than 60 s in the future.

**`PointSink`** is an interface with one method, `append(runId, userId, points)`, which finishes only when the points are safely stored. This step builds `PostgresPointSink`. Step 7 adds `KafkaPointSink`.

**`PointIngestService`**

| Method | Does |
| --- | --- |
| `handle(connection, points)` | Validates, shares the newest point with friends at once, stores all, then sends `ack` for the exact range |

**Order matters:** share first, because friends should not wait for a disk. Confirm last, because a confirmation is a promise that lets the phone forget the point.

**Tests first**

| Test | Expect |
| --- | --- |
| One point | Friends get it, then the sender gets `ack` |
| Storage fails | No `ack`. Friends still saw the position |
| Storage is slow by 5 s | Friends get the position straight away |
| The same batch twice | Stored once, confirmed twice |
| `seq` 5, 6, 8 | `BAD_BATCH`, nothing stored |
| A backfill of 200 points | Friends get one update, not 200 |
| A point claims another user or run | The extra field is ignored |
| Run not started | Refused |
| Mode `UPLOAD_ONLY` | Stored and confirmed, never shared |
| `heartRate` present | Removed from what friends receive. Step 5 adds the opt-in |

## 2.12 `SignalService` · You

| Method | Does |
| --- | --- |
| `send(runId, senderId, signalId, kind)` | Saves and shares. The same ID twice is one signal |
| `markReceived(signalId, userId)` | Updates the sender's screen |
| `respond(signalId, userId)` | Closes a call for help |
| `cancel(signalId, senderId)` | Only the sender |
| `openFor(runId)` | Sent in `welcome`, so a reconnecting runner hears what they missed |

"Wait" and "water" close by themselves after 2 minutes. "Help" stays open until someone responds or the sender cancels.

**Tests first**

| Test | Expect |
| --- | --- |
| Help sent while Alex is offline | Alex hears it on reconnecting |
| "Wait" sent 3 minutes ago | Not replayed |
| Same signal ID sent three times by a nervous phone | One signal |
| Two people respond at once | One recorded responder, the other told who |
| Someone else cancels | Refused |
| Fourth signal within 10 s | Throttled, except help, which always goes through |

## 2.13 Ending, removing and expiry · You

**`ControlChannel`** tells every gateway about removals and endings. **`RunExpiryJob`** ends runs older than 8 hours.

**Tests first**

| Test | Expect |
| --- | --- |
| Host ends the run | Every phone gets `runEnded` within 2 s and live positions are deleted from Redis |
| Host removes Alex | Alex is closed with 4403 and receives nothing more |
| Run 8 hours old | Ended |
| Two servers run the expiry job at once | Each run ends once |

## 2.14 App: accounts and network · AI draft

- **`ApiClient`**: one method per REST call. On a 401 it refreshes once and tries again.
- **`TokenStore`**: keeps tokens in the phone's secure storage.

**Tests first**

| Test | Expect |
| --- | --- |
| Five calls get a 401 together | One refresh, not five. Five would trip the stolen-token rule and log the runner out |
| Refresh fails | Back to login, with local runs kept |

## 2.15 App: `GroupState` · You

**Why:** one plain object describes everything the group screen shows. Messages go in, a new state comes out.

| Method | Does |
| --- | --- |
| `apply(message, now)` | Returns the next state. Changes nothing else |
| `markerFor(userId, now)` | Position, name, pace, distance from me, and `live`, `stale` or `noPositionYet` |

**Tests first**

| Test | Expect |
| --- | --- |
| Position 9 arrives after 10 | Ignored |
| No update for 10 s | Still live. At 11 s: stale, "last seen 11 s ago" |
| My own phone loses signal | Everyone turns stale, with a banner saying it is my connection |
| `welcome` after reconnecting | Replaces the old state completely |
| `memberLeft` | Marker disappears |
| Position for someone not in the list | Ignored |
| Same messages in the same order | Always the same state |

## 2.16 App: signals · You

**`RelativePosition`** has one method, `describe(me, myDirection, them)`, which gives "200 metres back" or "ahead". A runner is "back" when the direction to them differs from mine by more than 90°.

**`SignalOutbox`** saves signals before sending and retries until the server confirms.

**`SignalAnnouncer`** turns an incoming signal into a prompt. Help repeats every 15 s until someone responds.

**Tests first**

| Test | Expect |
| --- | --- |
| I run east, Sam is 200 m west | "Sam, 200 metres back, says wait for me" |
| Sam is within 20 m | "Sam says wait for me" |
| I have been standing still | Distance only, no "back" or "ahead" |
| Sent with no signal | "Not sent yet", then sent after reconnecting |
| "Wait" still unsent after 2 minutes | Dropped, and the runner is told |
| Help, nobody responds | Heard at 0, 15 and 30 s |
| Help, Alex responds | Everyone hears "Alex is going to Sam", and repeats stop |

## 2.17 App: screens · AI draft

Create run, join by code or QR, lobby, and the group map with three signal buttons.

**Tests first**

| Test | Expect |
| --- | --- |
| Help button tapped | Nothing is sent |
| Help button held 2 s | Sent, with progress shown while holding |
| First use of help | Says it does not contact emergency services |
| Solo run with the server off | Exactly as good as step 1 |
| Sharing location | A clear indicator is on screen |

## 2.18 Host it for friends · You

**Build**

- Expose only Caddy through Tailscale Funnel. Postgres and Redis get no public port.
- Secrets from an untracked environment file, with an example file in the repo.
- A script that checks the public address: health, login, and a WebSocket that connects and receives `welcome`.
- Stop the laptop sleeping while the server runs.

**Done when**

- A phone on mobile data, without Tailscale, passes the check script's steps.
- Scanning the public address shows only the port Funnel uses.
- A database backup can be made and restored. Try the restore.

## Gate

- [ ] Two phones run for 30 minutes on mobile data and see each other throughout. One should be an iPhone if you have it.
- [ ] Two gateways running at once: friends connected to different ones still see each other.
- [ ] Wait, water and help all heard with screens locked and music playing.
- [ ] Signals arrive in under 2 seconds for at least 19 of 20 tries.
- [ ] A removed runner stops seeing positions immediately.
- [ ] After the host ends the run, no phone shows a location indicator.
- [ ] Delete everything in Redis mid-run: markers return within seconds and no saved point is lost.
