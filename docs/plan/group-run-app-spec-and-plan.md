# Group run app: first draft spec

Dec 31, 2026 · @Joshua

An iPhone and Android app that keeps a running group together: everyone sees everyone live, anyone can get a route to anyone else, and directions, heart rate zones and music stay on one screen.

## Scope

Version 1 is done when five friends can finish a real run together without anyone getting lost or switching apps. The live group map comes first; every other feature plugs into that run screen.

| Feature | Version 1 | Later |
| --- | --- | --- |
| Pace tracking | Live and average pace, splits, target pace alerts, run history | Personal bests, hill-adjusted pace, trends |
| Group run | Start, invite, live map, falling-behind alert | Scheduled runs, race mode scored on effort |
| Route to a runner | Walking route that updates as they move | Suggested meeting point |
| Quick signals | Wait for me, water stop, I need help | Custom signals, headphone button shortcut |
| Walkie-talkie | Hold to talk, heard live by the whole group | Talk to one runner, talk from the headphone button |
| Route preview | Uphill and downhill colours, height chart, traffic light count | Suggest a flatter route or one with fewer lights |
| Route guidance | Import or pick a route, spoken turns, off-route alert | Offline maps |
| Heart rate | Bluetooth strap, live zone, zone alerts | Buzzing wristband |
| Music | Play, pause, skip, now playing | Playlist picker, shared group queue |
| Run replay | Play the whole group run back on a map | Export as a short video |
| Community routes | Publish, search nearby, save, run | Ratings, comments, reports |

**Not in version 1:** watch apps, training plans, public leaderboards and importing from Strava.

**Platforms:** iPhone and Android from the first version, with mixed groups in the same run. Every feature works on both except music, which differs because of Apple’s limits.

## Features

Everything below lives on one run screen: map on top, pace and heart rate zone in the middle, music controls at the bottom.

### Pace tracking

- The run screen shows current pace, average pace, distance and moving time, in kilometres or miles.
- Current pace is averaged over the last 15 seconds, because second-by-second GPS pace jumps around too much to use.
- Each kilometre or mile records a split and speaks it: “Kilometre 3, five forty-two”.
- Set a target pace range before the run. Staying outside it for 20 seconds triggers a prompt.
- The timer pauses at stops such as traffic lights. The runner can turn this off.
- Pace is worked out on the phone, so it works solo, without signal and with the server off.
- After the run: map, split table, pace and heart rate charts, saved to history.

### Group run

- The host starts a run for up to five people and shares a link, QR code or six-character code.
- Each runner sees everyone’s marker, distance from them, pace and time since last update.
- A runner with no signal turns grey with “last seen 40 s ago”. The app never shows an old position as live.
- **Falling-behind alert:** the group hears a prompt when someone is more than 150 m back for 20 seconds. The host can change both values.
- With a planned route, “behind” means distance along the route, so out-and-back routes work. Without one, it means straight-line distance to the nearest other runner.
- Sharing stops when a runner leaves, the host ends the run, or a maximum time passes.

### Route to another runner

- Tap a runner, then **Guide me**. The app draws a walking route and speaks the turns.
- The route recalculates when the target moves more than 30 m from its end point, at most once every 10 seconds.
- If the target goes offline, guidance leads to their last known position and says so.

### Quick signals

- Three large buttons on the run screen: **Wait for me**, **Water stop** and **I need help**.
- One tap speaks the message in everyone’s ears with the sender’s name and distance: “Sam, 200 metres back, says wait for me”.
- **I need help** needs a two-second hold to prevent accidents. It repeats until someone responds and offers them a route to the sender.
- The sender sees who received the signal. With no connection, the app says “not sent yet” and keeps trying.
- **I need help** alerts the group only. It does not contact emergency services, and the app says so.

### Walkie-talkie

- Hold the talk button, wait for the beep, speak, and let go. Everyone hears it as you speak, and their music lowers.
- One person talks at a time. If someone else is talking, the button shows their name and buzzes.
- A message can last up to 30 seconds.
- A runner who was offline hears it when they reconnect, if it is under two minutes old. Otherwise the app says who tried to reach them.
- **I need help** interrupts a voice message. Voice never delays live positions.
- Voice uses the phone’s own microphone where possible, because using an earbud microphone usually lowers music quality.
- Recordings are kept for 10 minutes for reconnecting runners, then deleted. They never appear in replays.

### Route guidance

- Import a GPX file, draw a route on the map, or pick one from the community tab.
- Turns are spoken about 50 m ahead and again at the turn. Music lowers while the prompt plays.
- More than 40 m off route for 10 seconds triggers an alert and a route back.
- The phone holds the full route from the start, so guidance keeps working without signal.

### Route preview

Every route shows its hills and traffic lights before the run starts, whether it was imported, drawn or shared.

- **Summary:** distance, total climb, total descent, steepest stretch, number of traffic lights and longest stretch without one.
- **Hills:** the route line is coloured by slope in the running direction. Within 2% counts as flat, 2 to 6% as uphill or downhill, and beyond 6% as steep.
- **Height chart:** sits under the map. Dragging along it moves a marker on the route.
- **Reverse:** one tap flips the direction and swaps the climbs and descents.
- **Traffic lights:** each stop shows as an icon. Lights within 40 m of each other on the route count as one stop.
- **During the run:** a spoken warning comes about 100 m before a climb: “Uphill for 400 metres”.
- **Limits:** lights missing from OpenStreetMap will not show, and heights can be wrong on bridges and in underpasses. The preview labels both as estimates.

### Heart rate zones

- Pair any strap that uses the standard Bluetooth heart rate service.
- Zones start as five bands based on maximum heart rate. The runner can type in their own limits.
- Pick a target zone before the run. Fifteen seconds above it triggers “Zone 3, ease off”; fifteen seconds below triggers “pick it up”.
- Prompts repeat at most once a minute.
- Heart rate stays private unless the runner turns on sharing for that run.

### Music

- **Android:** controls whatever is already playing, including Spotify, through [media session controls](https://developer.android.com/reference/android/media/session/MediaSessionManager). The runner grants notification access once.
- **iPhone:** Apple offers no general way to control another app’s music, so each service is connected separately. Spotify uses its [iOS SDK](https://github.com/spotify/ios-sdk), and Apple Music uses Apple’s own tools.
- **Spotify limit:** a new developer app allows only [five approved users and requires Premium](https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security). Plan for at most five people using Spotify controls on iPhone.
- **Everyone else:** the usual lock screen and headphone controls keep working during a run.

### Run replay

- After a group run, every runner’s marker moves along the map together, at 1 to 60 times real speed.
- A timeline marks splits, quick signals, falling-behind alerts and lost signal. Tapping one jumps to that moment.
- Replay uses the repaired tracks, so points sent late after a dead zone appear in the right place.
- Only members of the run can watch. Heart rate shows only for runners who shared it.

### Community routes

- Publish any finished run or drawn route with a name, distance, climb, surface and notes such as lighting or water points.
- Search by distance from here, length and surface. Save a route or start a group run from it.
- Publishing cuts the first and last 200 m by default, so a route does not reveal someone’s home.

## Architecture

A position travels phone, gateway, Redis, gateway, friends’ phones. Kafka and Flink receive a copy, so history and alerts can fall behind without freezing the map.

*Diagram: Live positions take a short path; history takes a separate one (system architecture · blue is the live path)*

iPhone and Android app (Flutter) · GPS, heart rate strap, map, spoken directions, music controls · Keeps unsent points until the server confirms them\
Live gateway · Spring Boot WebSocket · Checks group membership\
App API · Spring Boot REST · Login, runs, routes\
GraphHopper · Walking routes, turns, hills · OpenStreetMap data\
Redis · Latest position per runner · Passes updates to the group\
PostgreSQL · TimescaleDB for track points · PostGIS for finding routes nearby\
Kafka · Durable log of every point · Split by run\
Flink · Orders late points, removes duplicates, builds clean tracks · Detects falling behind and off route\
WebSocket, live points\
HTTPS, runs and routes\
live positions\
saved records\
every point\
alerts\
clean tracks

- **Flutter for the phone app:** one codebase covers iPhone and Android, and its language, Dart, reads much like Java. The server stays entirely Java. Background location, Bluetooth, music and voice need small native parts in Swift and Kotlin or Java.
- **WebSocket, not MQTT:** one connection type is enough for phones. MQTT earns its place only if the ESP32 wristband later connects on its own.
- **GraphHopper, not Google Maps:** it is [open source, written for Java servers, and offers a walking profile and turn instructions](https://github.com/graphhopper/graphhopper). It runs beside the server, with no charge per route.
- **MapLibre for the map:** it draws OpenStreetMap data from a tile provider. OpenStreetMap’s own tile server [does not allow offline downloads or guarantee service](https://operations.osmfoundation.org/policies/tiles/).
- **Flink is a deliberate stretch:** five friends do not need it. It is here for late-data handling at simulated scale, and the design doc should say so.

* **Hills:** GraphHopper [adds height data to its map](https://github.com/graphhopper/graphhopper/blob/master/docs/core/elevation.md) once switched on. Heights are smoothed before slopes are worked out, because raw data is coarse.
* **Traffic lights:** OpenStreetMap stores them as [points on the road](https://wiki.openstreetmap.org/wiki/Tag:highway=traffic_signals). An import job copies them into PostGIS, which finds those along a route. Large junctions can have several points, hence the 40 m grouping.
* **Quick signals:** these use the live path through Redis, so they never wait for Kafka or Flink.
* **Java 21 for all our own services and Flink jobs:** it is the newest version [Flink’s build lists](https://github.com/apache/flink). GraphHopper runs in its own container on Java 25.

## Live location

Each phone sends one point per second, numbered in order. Those numbers are what make retries, gaps and duplicates safe to handle.

```json
{
  "runId": "r_82f1",
  "seq": 1042,
  "capturedAt": "2027-01-09T07:14:03.120Z",
  "lat": 0.0,
  "lon": 0.0,
  "accuracyM": 6.5,
  "speedMps": 2.9,
  "heartRate": 148
}
```

The server takes the runner’s identity from the login token, never from the message.

| Problem | Handling |
| --- | --- |
| GPS noise | Drop points with accuracy worse than 30 m or impossible speed, then smooth the rest with a Kalman filter on the phone. Measure distance from the phone’s speed reading, because adding up small GPS hops overstates it |
| Dead zones | Save points on the phone, reconnect with increasing waits, then resend everything not yet confirmed |
| Late data | Late points repair the saved track but never move the live marker backwards. Flink’s minute-by-minute stats use capture time with a 2-minute allowance. Alerts act at once |
| Duplicates | The database keeps one row per run, runner and sequence number |
| Clock drift | The phone measures its offset from the server at connect and every 5 minutes, then corrects capture times |
| Under one second | Live points skip Kafka and Flink on their way to friends, so slow processing cannot delay the map |
| App killed or screen off | Android: a location foreground service, [started while the app is visible](https://developer.android.com/develop/background-work/services/fgs/restrictions-bg-start). iPhone: location updates started on screen with a [background activity session](https://developer.apple.com/documentation/corelocation/handling-location-updates-in-the-background). One developer [reported updates stopping after 2 to 5 minutes](https://developer.apple.com/forums/thread/844579) on iOS 27 with a library that skipped that session, so test this first |

## Data and API

PostgreSQL holds everything lasting, with PostGIS for map searches and TimescaleDB for the point stream. Redis holds only live state and can be wiped without losing a run.

| Record | Main fields |
| --- | --- |
| User | Name, maximum heart rate, zone limits |
| Run | Host, route, status, join code, start, end |
| Run member | Run, user, role, shares heart rate, joined, left |
| Track point | Run, user, sequence, capture time, position, accuracy, heart rate |
| Split | Run, user, number, distance, moving time, average heart rate |
| Route | Owner, line with heights, distance, climb, descent, light count, surface, notes, private or public |
| Traffic light | OpenStreetMap ID, position, import date |
| Run event | Run, user, type (fell behind, off route, went offline, quick signal), time |

| Call | Purpose |
| --- | --- |
| `POST /runs` | Start a run and get a join code |
| `POST /runs/{id}/members` | Join with a code |
| `POST /runs/{id}/end` | Host ends the run |
| `GET /runs/{id}/track` | Finished tracks |
| GET /runs/{id}/replay | All tracks and events on one timeline |
| POST /routes/preview | Slopes, climb and traffic lights for a route |
| `POST /directions` | Walking route between two points |
| `POST /routes`, `GET /routes?near=` | Publish and search routes |
| `WS /live/{runId}` | Send points, quick signals and voice; receive positions, events, voice and confirmations |

## Hosting

The whole server runs from one Docker Compose file, so moving from laptop to AWS changes settings, not code.

| Stage | Setup | Limits |
| --- | --- | --- |
| Laptop, you only | Your phone reaches the laptop over Tailscale | Laptop must stay awake and online |
| Laptop, with friends | [Tailscale Funnel](https://tailscale.com/docs/features/tailscale-funnel) gives a public HTTPS address, so friends need no Tailscale app | In beta, with bandwidth caps. The address is public, so every call needs a login |
| AWS, first step | The same Compose file on one EC2 server | One machine, so no protection if it fails |
| AWS, scaled | Containers on ECS, managed Kafka (MSK), Redis (ElastiCache) and PostgreSQL (RDS) | Costs money even when idle. Price it before switching on |

- Server address, passwords and keys come from environment settings, never the code.
- Infrastructure is written in Terraform from the first AWS step.
- Amazon’s [RDS extension list](https://docs.aws.amazon.com/AmazonRDS/latest/PostgreSQLReleaseNotes/postgresql-extensions.html) includes PostGIS, but TimescaleDB did not appear in the versions checked (18 and 19). Plan to run TimescaleDB yourself or use plain partitioned tables on RDS.
- Installing on iPhones: with no Mac, builds run on a cloud service such as [Codemagic](https://blog.codemagic.io/how-to-build-and-distribute-ios-apps-without-mac-with-flutter-codemagic/) and reach phones through TestFlight. This needs the Apple Developer Program at US$99 a year. Debugging live on an iPhone still needs a Mac, so rent a cloud one by the hour if a bug demands it. Android builds can be shared directly.

## Privacy and safety

The app handles live location and heart rate, so sharing is off by default and ends with the run.

- Only current members of a run can see its positions. The server checks this on every connection.
- Join codes expire when the run ends, and the host can remove a runner.
- The phone shows a visible indicator whenever location is being shared.
- Runners can delete a run or their whole account, including stored points.
- Alerts are spoken, so nobody has to look at the screen while crossing a road.
- Walking routes can include unsafe or closed paths. The app says so before the first guided run.

## Targets and tests

These are goals to measure against, not results. Only measured numbers go on the resume, with simulated load labelled as simulated.

| Measure | Target | Test |
| --- | --- | --- |
| Phone send to friend’s screen | Under 1 second for 95% of points, both online | Matched, clock-corrected timestamps |
| Points lost after a dead zone | 0 | Airplane mode for 5 minutes mid-run |
| Points lost when a Kafka broker dies | 0 | Kill one of three brokers under load |
| Simulated load | 10,000 runners in groups of 5, about 10,000 points in and 40,000 out per second | Java load generator replaying recorded runs |
| Battery | Under 15% an hour with screen off | One-hour run on a real iPhone and a real Android phone |
| Distance and average pace | Within 2% of the true value | Run a measured course on both phone types |
| Quick signal delivery | Under 2 seconds for 95%, both online | Matched timestamps between two phones |
| Traffic lights found | At least 90% of real stops | Count them by hand on three routes you know |
| Voice delay, mouth to ear | Under 1 second for 95%, both online | Record a clap on two phones side by side |
| Falling-behind alert | Under 30 seconds after someone drops back | Replayed run with a known drop |

A laptop may not reach the full load target. Record what it does reach, then repeat on AWS.

## Build order

Each step ends with something usable on a real run. Do not start the next until its check passes.

1. **Record a run.** Background location, map, live pace, splits and saved track on iPhone and Android. *Check: a one-hour run with the screen off has no gaps on either phone.*
2. **See each other.** Login, join code, gateway, Redis, live markers and quick signals. *Check: an iPhone and an Android phone track each other on a real run.*
3. **Survive bad signal.** Phone storage, resend, duplicates and clock correction. *Check: five minutes offline loses nothing.*
4. **Find each other.** GraphHopper, route to a runner, imported routes, spoken turns, and the hill and traffic light preview. *Check: finish an unfamiliar route without opening Google Maps.*
5. **Stay on one screen.** Heart rate strap, zone alerts and music controls. *Check: a zone 2 run without switching apps.*
6. **Talk to each other.** Hold-to-talk voice, one speaker at a time, and catch-up after a dead zone. *Check: three phones hold a conversation on a real run while music plays.*
7. **Process the stream.** Kafka, Flink, history, run replay and falling-behind alerts. *Check: a killed broker loses nothing.*
8. **Share routes.** Publish, search and save. *Check: a friend runs a route you published.*
9. **Prove it.** Load tests, dashboards, AWS and a two-minute demo video.

Steps 1 to 3 already make a strong demo if time runs short.

## Open questions

- [ ] Which phone do you run with? Without a Mac, testing on Android is much faster than on iPhone.
- [ ] Which map tile provider? Compare free limits and offline terms.
- [ ] Should strangers be able to publish routes, or only friends at first? Public publishing needs reporting and moderation.
