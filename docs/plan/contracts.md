# Contracts

The single source of truth for anything two parts of the system both rely on. If code and this file disagree, one of them has a bug. Change this file in the same commit as the code.

## Conventions

- Distances in metres, speeds in metres per second, durations in milliseconds unless a name says otherwise. Convert to minutes per kilometre only when showing or speaking.
- Times in JSON are ISO 8601 in UTC with milliseconds.
- IDs are random UUIDs, made by whoever creates the thing. That makes retries safe.
- Latitude comes before longitude in our own messages. GeoJSON and GraphHopper use longitude first, so convert at the edge and nowhere else.

## Thresholds

Put these in one configuration class per side. Tests refer to the names, not the numbers.

| Name | Value | Used by |
| --- | --- | --- |
| `MAX_ACCURACY_M` | 30 | Dropping poor GPS fixes |
| `MAX_RUN_SPEED_MPS` | 12 | Dropping impossible jumps |
| `PACE_WINDOW` | 15 s | Current pace |
| `PACE_HOLD` / `ZONE_HOLD` | 20 s / 15 s | Pace and heart rate prompts |
| `PROMPT_MIN_GAP` | 60 s | Repeating either prompt |
| `PAUSE_BELOW` / `RESUME_ABOVE` | 0.7 / 1.2 m/s | Auto-pause |
| `STALE_AFTER` | 10 s | Greying out a runner |
| `MAX_MEMBERS` | 5 | Group size |
| `MAX_RUN_LENGTH` | 8 h | Automatic end of a run |
| `LATE_UPLOAD_WINDOW` | 24 h | Sending points after a run ends |
| `BATCH_MAX` | 200 points | One message of points |
| `BACKOFF_BASE` / `BACKOFF_MAX` | 1 s / 30 s | Reconnecting |
| `OFF_ROUTE_M` / `OFF_ROUTE_HOLD` | 40 m / 10 s | Off-route alert |
| `TURN_SOON_M` / `TURN_NOW_M` | 50 / 10 m | Spoken turns |
| `REROUTE_MOVED_M` / `REROUTE_MIN_GAP` | 30 m / 10 s | Following a runner |
| `FLAT_GRADE` / `STEEP_GRADE` | 2% / 6% | Slope colours |
| `CLIMB_NOISE_M` | 3 | Ignoring height noise |
| `LIGHT_NEAR_ROUTE_M` | 15 | Matching lights to a route |
| `LIGHT_GROUP_GAP_M` / `LIGHT_GROUP_SPAN_M` | 40 / 80 | Merging lights at one junction |
| `BEHIND_M` / `BEHIND_HOLD` | 150 m / 20 s | Falling behind. The host can change both |
| `BEHIND_CLEAR_M` | 100 | Caught up again |
| `OFFLINE_AFTER` | 30 s | "Went offline" event |
| `TALK_MAX` | 30 s | One voice message |
| `FLOOR_LEASE` | 3 s | Losing the right to talk after a disconnect |
| `VOICE_KEEP` / `VOICE_CATCH_UP` | 10 min / 2 min | Stored voice; what a reconnecting runner still hears |
| `TRIM_M` | 200 | Hiding the ends of a shared route |

## REST

All paths sit under `/api`. Everything except register, login and refresh needs `Authorization: Bearer <access token>`. Errors use the standard problem format (`application/problem+json`) with a `code` field from the last table in this file.

| Call | Does | Step |
| --- | --- | --- |
| `POST /auth/register` | Creates an account. Needs an invite code | 2 |
| `POST /auth/login` | Returns an access token and a refresh token | 2 |
| `POST /auth/refresh` | Swaps a refresh token for a new pair | 2 |
| `POST /auth/logout` | Cancels the refresh token | 2 |
| `GET /me`, `PATCH /me` | Name, maximum heart rate, zone limits | 2, 5 |
| `POST /runs` | Creates a run in the lobby and returns its join code | 2 |
| `POST /runs/join` | Joins with a code | 2 |
| `GET /runs/{id}` | Run, members, settings, route | 2 |
| `PATCH /runs/{id}` | Host changes the falling-behind values or the route | 2 |
| `POST /runs/{id}/start`, `/end` | Host only | 2 |
| `POST /runs/{id}/leave` | A member leaves | 2 |
| `DELETE /runs/{id}/members/{userId}` | Host removes a runner | 2 |
| `POST /runs/{id}/finish` | A runner reports their last sequence number and splits | 3 |
| `GET /runs/{id}/completeness` | Expected and stored points per runner | 3 |
| `GET /runs/{id}/track`, `/replay`, `/stats` | Finished run data. Members only | 3, 7 |
| `DELETE /runs/{id}` | Deletes the caller's own data from the run | 8 |
| `POST /directions` | Walking route through two or more points | 4 |
| `POST /routes/import` | GPX text in, private route out | 4 |
| `POST /routes/preview` | Slopes, climb and lights for a line | 4 |
| `POST /routes`, `GET /routes/{id}`, `DELETE /routes/{id}` | Save, read, delete a route | 4 |
| `POST /routes/{id}/publish` | Makes a trimmed public copy | 8 |
| `GET /routes?near=` | Search public routes | 8 |
| `PUT /routes/{id}/saved`, `DELETE /routes/{id}/saved` | Keep or drop someone's route | 8 |
| `POST /routes/{id}/reports` | Report a route | 8 |
| `DELETE /me` | Deletes the account and all its data | 8 |

## Live connection

Address: `WS /live/{runId}` with the access token in the `Authorization` header, never in the address, because addresses end up in logs.

Text messages are JSON objects with a `type`. Unknown types are ignored and counted, so old and new app versions can share a run.

### Phone to server

| Type | Fields | Meaning |
| --- | --- | --- |
| `hello` | `protocol` | First message. The server answers with `welcome` |
| `points` | `points[]` | 1 to 200 points with consecutive `seq` values |
| `timeSync` | `t0` | Clock question (step 3) |
| `signal` | `signalId`, `kind` | `WAIT`, `WATER` or `HELP` |
| `signalReceived` | `signalId` | "My phone played this" |
| `signalRespond` | `signalId` | "I'm coming" |
| `signalCancel` | `signalId` | Sender is fine now |
| `talkRequest` | `talkId` | Asks to speak (step 6) |
| `talkEnd` | `talkId`, `lastChunk` | Button released |

### Server to phone

| Type | Fields | Meaning |
| --- | --- | --- |
| `welcome` | `serverTime`, `mode`, `nextSeq`, `members[]`, `positions[]`, `openSignals[]` | `mode` is `LIVE` or `UPLOAD_ONLY` |
| `ack` | `fromSeq`, `toSeq` | These exact points are safely stored |
| `position` | `userId`, plus a point's fields | A runner moved |
| `memberJoined`, `memberLeft` | `userId`, `name` | |
| `signal` | `signalId`, `userId`, `kind`, `sentAt` | |
| `signalStatus` | `signalId`, `receivedBy[]`, `respondedBy`, `open` | |
| `event` | `eventId`, `eventType`, `userId`, `at`, `detail` | Falling behind and similar (step 7) |
| `timeSyncReply` | `t0`, `t1`, `t2` | |
| `talkGranted`, `talkDenied` | `talkId`; `speakerId` when denied | |
| `talkStarted`, `talkEnded` | `talkId`, `userId`; `lastChunk`, `reason` when ended | |
| `talkMissed` | `talkId`, `userId`, `startedAt` | Too old to play |
| `runEnded` | `endedAt` | |
| `error` | `code`, `message` | |

### Fixed values

| Field | Values |
| --- | --- |
| `eventType` | `FELL_BEHIND`, `CAUGHT_UP`, `LEFT_ROUTE`, `BACK_ON_ROUTE`, `WENT_OFFLINE`, `BACK_ONLINE` |
| `talkEnded` reason | `DONE`, `TOO_LONG`, `LOST`, `LEFT_RUN` |
| Signal `kind` | `WAIT`, `WATER`, `HELP` |

### One point

```json
{
  "seq": 1042,
  "capturedAt": "2027-01-09T07:14:03.120Z",
  "lat": 0.0012345,
  "lon": 0.0054321,
  "accuracyM": 6.5,
  "speedMps": 2.9,
  "distanceM": 3021.4,
  "heartRate": 148
}
```

`seq` starts at 1 for each runner in each run and is given out after bad fixes are dropped, so there are never holes. `distanceM` is the running total. `heartRate` may be missing. There is no user ID or run ID, because the connection already knows both.

### Closing codes

| Code | Meaning | Phone should |
| --- | --- | --- |
| 4401 | Token invalid or expired | Refresh the token, then reconnect |
| 4403 | Not a member, or removed | Stop and tell the runner |
| 4404 | No such run | Stop |
| 4409 | Same runner connected from another phone | Stop and say so |
| 4410 | Upload window closed | Stop and keep the local copy |
| Any other | Network trouble | Reconnect with increasing waits |

### Voice chunk (binary message, step 6)

| Bytes | Content |
| --- | --- |
| 0 | Format version, 1 |
| 1 | Kind, 1 = audio |
| 2 to 17 | Talk ID |
| 18 to 21 | Chunk number from 0, big-endian |
| 22 onward | Five 20 ms Opus packets, each with a 2-byte big-endian length in front |

One chunk is 100 ms of speech, roughly 300 bytes of audio at 24 kbit/s.

## Database

| Table | Columns | Rules |
| --- | --- | --- |
| `app_user` | id, email, password_hash, display_name, max_hr, zone_limits, created_at | Email unique, ignoring case |
| `refresh_token` | id, user_id, family_id, token_hash, expires_at, used_at, revoked_at | Store the hash, never the token |
| `run` | id, host_id, route_id, status, join_code, behind_m, behind_hold_s, started_at, ended_at, created_at | Status is `LOBBY`, `ACTIVE` or `ENDED`. Join code unique among runs that have not ended |
| `run_member` | run_id, user_id, role, shares_hr, joined_at, left_at, removed, last_seq | Key: run and user |
| `track_point` | run_started_at, run_id, user_id, seq, captured_at, lat, lon, accuracy_m, speed_mps, distance_m, heart_rate, received_at | Key: run_id, user_id, seq, run_started_at. TimescaleDB splits it by `run_started_at` |
| `split` | run_id, user_id, number, distance_m, moving_ms, avg_hr | Key: run, user, number |
| `run_event` | id, run_id, user_id, type, occurred_at, detail | ID comes from the sender, so repeats are ignored |
| `minute_stats` | run_id, user_id, minute, avg_speed_mps, avg_hr, points | Key: run, user, minute |
| `route` | id, owner_id, source_route_id, name, line, start_point, distance_m, climb_m, descent_m, light_count, surface, notes, instructions, visibility, created_at | `line` holds longitude, latitude and height. Visibility is `PRIVATE` or `PUBLIC` |
| `saved_route` | user_id, route_id, saved_at | |
| `route_report` | id, route_id, reporter_id, reason, created_at, resolved_at | One per person per route |
| `traffic_light` | osm_id, position, imported_at | Position has a spatial index |

**Why `run_started_at` is in the `track_point` key:** TimescaleDB requires the column it splits by to be part of every unique key. Splitting by `captured_at` would put a changeable value in the key, and a corrected retry would slip in as a second row. The run's start time is set once by the server and never changes.

## Redis

Everything here can be lost without losing a run. Run Redis without saving to disk, so voice never reaches a disk either.

| Key or channel | Type | Holds | Expires |
| --- | --- | --- | --- |
| `run:{id}:latest` | Hash | Newest position per runner | 24 h |
| `run:{id}:signals` | Hash | Open quick signals | 24 h |
| `run:{id}:floor` | String | Who is talking, and which talk | 3 s, renewed |
| `talk:{talkId}` | List | Voice chunks for catching up | 10 min |
| `run:{id}:talks` | List | Recent talk IDs, speakers and times | 10 min |
| `throttle:{name}:{who}` | Counter | Login, join and directions limits | The limit's window |
| `run:{id}:live` | Channel | Positions, signals, members, events | |
| `run:{id}:voice` | Channel | Voice chunks | |
| `run:{id}:control` | Channel | Member removed, run ended | |

## Kafka (step 7)

Three brokers, three copies of each topic, at least two copies written before a send counts as done.

| Topic | Key | Holds | Kept |
| --- | --- | --- | --- |
| `run-points` | Run ID | Every point, with user ID and arrival time | 7 days |
| `run-config` | Run ID | Route line and alert settings | Latest per run |
| `run-events` | Run ID | Falling behind, caught up, off route, offline, back online | 7 days |
| `run-points-late` | Run ID | Points too late for the minute stats | 7 days |

The run ID is the key so that one group's points stay in order on one partition.

## Error codes

| Code | Status | When |
| --- | --- | --- |
| `VALIDATION_FAILED` | 400 | A field is missing or out of range |
| `BAD_CREDENTIALS` | 401 | Wrong email or password. Never say which |
| `INVITE_REQUIRED` | 403 | Registering without a valid invite code |
| `NOT_HOST` / `NOT_MEMBER` | 403 | |
| `CODE_NOT_FOUND` | 404 | Wrong or expired join code. Same answer for both |
| `RUN_FULL` / `RUN_ENDED` / `ALREADY_STARTED` | 409 | |
| `TOO_MANY_ATTEMPTS` | 429 | Includes when to retry |
| `NO_ROUTE_FOUND` | 422 | GraphHopper found no walking route |
| `ROUTE_TOO_SHORT_TO_HIDE` | 422 | Trimming would leave almost nothing |
| `ROUTING_UNAVAILABLE` | 503 | GraphHopper is down |
| `BAD_BATCH` | WebSocket | Sequence numbers not consecutive, or more than 200 points |
| `BAD_TIME` | WebSocket | A point is more than 60 s in the future. The phone re-checks its clock and resends |

## Shared test cases

These JSON files hold inputs and expected outputs. The Java and Dart tests both read them, so the two versions of the same logic cannot drift apart.

| File | Covers |
| --- | --- |
| `testdata/geo.json` | Distance and direction between points |
| `testdata/route-progress.json` | Position along a route, including out-and-back |
| `testdata/off-route.json` | When the off-route alert starts and clears |
| `testdata/messages/*.json` | One example of every message type |
| `testdata/runs/*.json` | Recorded and generated runs for replaying |
