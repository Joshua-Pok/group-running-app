# Step 4: Find each other, and know the route

**Goal:** directions to any friend, spoken guidance along a route, and a preview of hills and traffic lights before you set off.

The phone does the live work (progress, turns, alerts) so that it survives lost signal. The server does the heavy work (routing, heights, lights) before the run or when online.

## 4.1 GraphHopper and `RoutingClient` · AI draft (container), You (client)

**Build**

- A GraphHopper container with an OpenStreetMap extract covering where you run, a walking profile, heights switched on and smoothing enabled. Keep the version and extract date in a decision note.
- An interface `RoutingClient`, so the rest of the server never sees GraphHopper's format.

| Method | Does |
| --- | --- |
| `route(points)` | Walking route through two or more points |
| `match(points)` | Snaps a recorded line to real paths and returns turns |

Both return a `WalkingRoute`: points with height, distance, surfaces and turn instructions. Each instruction has its text, its kind and its distance along the route.

**Tests first**

| Test | Expect |
| --- | --- |
| Recorded GraphHopper reply | Becomes a `WalkingRoute` with latitude and longitude the right way round |
| Instruction positions | Never decrease, and the last equals the route length |
| No walking route | `NO_ROUTE_FOUND` |
| Slow or down | `ROUTING_UNAVAILABLE` within 3 s, not a hung request |
| One test against the real container | A known short trip gives a sensible distance |

## 4.2 Directions endpoint · You

| Method | Does |
| --- | --- |
| `DirectionsService.directions(userId, points)` | Checks, throttles, asks `RoutingClient` |

Limits: 2 to 25 points, 100 km in total, 20 requests a minute per runner.

**Tests first**

| Test | Expect |
| --- | --- |
| One point, or 26 | `VALIDATION_FAILED` |
| 21st request in a minute | `TOO_MANY_ATTEMPTS` |
| Logs after a request | No exact coordinates |

## 4.3 `RouteLine` and `RouteProgress` · You, in Dart and Java

**Why:** turns, off-route alerts, "distance back" and hill warnings all need one answer: how far along the route is this runner?

**The trap:** on an out-and-back route, the way home covers the same ground. Taking the nearest point on the line would send your progress back to the start. Search only near where the runner was a moment ago.

**`RouteLine`**

| Method | Does |
| --- | --- |
| `lengthM` | |
| `project(position, fromM, toM)` | Closest place on that stretch: distance along, and distance off |
| `positionAt(alongM)` | |

**`RouteProgress`**

| Method | Does |
| --- | --- |
| `update(position)` | Returns distance along, distance off and distance remaining |

Search from 50 m behind to 200 m ahead of the last answer. If that finds nothing within 40 m, search the rest of the route ahead, then all of it.

**Tests first** (in `testdata/route-progress.json`, used by both languages). Route: (0, 0) to (0, 0.01), 1,111.95 m.

| Test | Given | Expect |
| --- | --- | --- |
| Beside the line | (0.0001, 0.005) | 555.98 m along, 11.12 m off |
| Out and back, on the way home | Last progress 1,700 m, now at (0, 0.004) | 1,779.12 m, not 444.78 m |
| Same place on the way out | Last progress 430 m | 444.78 m |
| Before the start, past the end | | 0, and the full length |
| Loop crossing itself | At the crossing | Stays on the current leg |
| Signal gap, 600 m further on | | Finds the new place |
| Shortcut skipping a loop | | Moves forward, not back |
| Repeated points in the route | | No division by zero |

## 4.4 `OffRouteDetector` · You, in Dart and Java

| Method | Does |
| --- | --- |
| `add(time, distanceOffM, accuracyM)` | Returns nothing, `leftRoute` or `backOnRoute` |

Leave after 10 s beyond 40 m. Return after 5 s within 25 m. Ignore fixes whose accuracy is worse than 25 m.

When it fires, the app asks for directions to a point on the route a little ahead of where the runner left it. With no signal, it shows an arrow and distance to the route instead.

**Tests first** (in `testdata/off-route.json`)

| Test | Expect |
| --- | --- |
| 45 m off from 0 s | `leftRoute` at 10 s, once |
| 45 m off for 9 s | Nothing |
| Between 25 and 40 m after leaving | Still off route |
| Poor accuracy for 20 s | Nothing |
| Offline | Arrow back to the route, no error |

## 4.5 `TurnAnnouncer` · You

| Method | Does |
| --- | --- |
| `update(alongM)` | Returns prompts that are now due |

Speak at 50 m before a turn and again within 10 m of it. Each once.

**Tests first**

| Test | Expect |
| --- | --- |
| Turn at 500 m, passing 449, 450, 451 m | One "in 50 metres, turn left" at 450 |
| Passing 490 m | One "turn left now" |
| Signal gap from 440 to 495 m | Only "turn left now" |
| Jump from 440 to 520 m | Neither, because the turn has passed |
| Turns at 500 and 515 m | "Turn left, then turn right" |
| Going back over the same place | Nothing repeated |
| Last 50 m | "Route finished" at the end |

## 4.6 `TargetFollower` · You

**Why:** this answers the problem you started with. Tap a friend and be guided to them while they keep moving.

| Method | Does |
| --- | --- |
| `update(me, target, now)` | Returns `keep`, `reroute`, `arrived` or `targetLost` |

Reroute when the target is over 30 m from the end of the current route, at most every 10 s. Arrived within 15 m. Lost when the target's position is stale: keep guiding to the last known place and say so.

**Tests first**

| Test | Expect |
| --- | --- |
| Target moves 29 m, then 31 m | `keep`, then `reroute` |
| Target runs steadily at 3 m/s | A reroute about every 11 s |
| Target moves 31 m only 5 s after a reroute | Waits until 10 s |
| Reply for an older request arrives late | Ignored |
| Target goes offline | "Sam's signal is lost. Guiding you to where they were 40 seconds ago" |
| Target comes back | Reroutes |
| Target leaves the run | Stops and says so |
| I am offline | Arrow and distance |
| Within 15 m | "You've reached Sam", once |

## 4.7 `GpxParser` · You

| Method | Does |
| --- | --- |
| `parse(stream)` | Returns a name and a list of points, or a clear error |

**Security:** GPX is XML, and XML can tell a careless parser to read files from your server. Switch off external entities and document types.

**Tests first**

| Test | Expect |
| --- | --- |
| Track, route, and several segments | All read. Segments joined in order |
| A file that tries to include a server file | Refused, and nothing is read |
| A file that expands to gigabytes | Refused quickly |
| Over 10 MB or 50,000 points | Refused |
| Impossible coordinates, one point, empty file | A clear message for each |
| Files exported from two other running apps | Read correctly |

## 4.8 `RouteImportService` · You

Snap the line to real paths with `match`. If less than 90% of it matches, such as a line across a field, keep the original line and use `TurnFinder` to work out turns from its shape.

| Method | Does |
| --- | --- |
| `RouteImportService.importGpx(userId, text)` | Returns a private route |
| `TurnFinder.turns(line)` | A turn wherever direction changes by 45° or more within 20 m |

**Tests first**

| Test | Expect |
| --- | --- |
| Line on real paths | Uses matched turns |
| Line across a field | Keeps the shape. Turns come from `TurnFinder` |
| GraphHopper is down | Import still works without street names |
| Right-angle corner | One right turn |
| Gentle curve through 90° over 200 m | No turn |
| U-turn on an out-and-back | "Turn around" |

## 4.9 Hills · You

Three small classes, each feeding the next.

| Class and method | Does |
| --- | --- |
| `ElevationProfile.from(line)` | Heights every 10 m, with single spikes removed and then smoothed over 50 m |
| `ClimbCounter.count(profile)` | Total climb and descent, ignoring wobbles under 3 m |
| `SlopeSegmenter.segments(profile)` | Stretches marked flat, uphill, downhill, steep uphill or steep downhill |

**How the climb count works:** remember the last turning point. Count a climb only once the ground has risen 3 m from there, and close it once it has fallen 3 m from the top.

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| Small wobbles in a climb | Heights 10, 12, 11, 13, 12, 14 | Climb 4, descent 0 |
| Noise only | 10, 11, 10, 11, 10 | 0 and 0 |
| Up, small dip, up, down | 0, 10, 8, 20, 5 | Climb 20, descent 15 |
| Same, reversed | 5, 20, 8, 10, 0 | Climb 15, descent 20 |
| Slopes | 500 m flat, 400 m rising 16 m, 100 m rising 8 m | Flat, uphill, steep uphill. Joins within 30 m of the true place |
| Limits | Exactly 2% and exactly 6% | Flat, and uphill |
| One bad height | A 15 m spike at one sample on flat ground | Flat, 0 climb |
| Short blip | 30 m of 3% between flat stretches | Merged into flat. Nothing shorter than 50 m |
| Property: any profile | | Stretches cover the route with no holes or overlaps |

## 4.10 `TrafficLightImporter` · You

**Build:** a script that uses the `osmium` tool to pull signals out of the same map extract GraphHopper uses, then a Java importer that loads the result.

Include points tagged as traffic signals, and pedestrian crossings tagged as having signals.

| Method | Does |
| --- | --- |
| `importFile(path)` | Adds and updates lights, then removes those no longer in the file |

**Tests first**

| Test | Expect |
| --- | --- |
| Import twice | Same number of lights |
| A light missing from the second file | Removed |
| An empty or half-written file | Refused, and the old data stays |
| A zebra crossing without signals | Not imported |

## 4.11 Lights along a route · You

| Class and method | Does |
| --- | --- |
| `TrafficLightRepository.near(line, 15 m)` | Candidate lights, found by Postgres |
| `RouteLightMatcher.passes(line, lights)` | Every time the route passes each light, as distance along |
| `LightGrouper.group(passes)` | Merges passes up to 40 m apart, with no group longer than 80 m |
| `LightStats.longestClearStretch(lengthM, stops)` | Includes the stretches at the start and end |

**The trap:** an out-and-back route passes the same light twice, and you may stop both times. A database "nearest point" answer gives only one.

**Tests first**

| Test | Given | Expect |
| --- | --- | --- |
| Big junction | Passes at 100, 135 and 170 m | 1 stop |
| Just too far apart | 100 and 141 m | 2 stops |
| Exactly 40 m | 1,000 and 1,040 m | 1 stop |
| Long run of lights | 0, 35, 70 and 105 m | 2 stops: the first three, then the last |
| Out and back | One light at 444.78 m on a 2,223.90 m route | 2 stops |
| Light 14 m and 16 m from the line | | Counted, not counted |
| Clear stretch | 5,000 m with stops at 1,000 and 3,500 | 2,500 m |
| No lights | 5,000 m | 0 stops, 5,000 m clear |

## 4.12 `RoutePreviewService` · You

| Method | Does |
| --- | --- |
| `preview(line)` | Distance, climb, descent, steepest stretch, slopes, light stops, longest clear stretch, height chart points |
| `RoutePreview.reversed()` | The same route the other way |

**Tests first**

| Test | Expect |
| --- | --- |
| Reverse | Climb and descent swap, uphill becomes downhill, light count is the same |
| Property: reverse twice | The original |
| 10 km route | Answer in under 1 second |
| 50 km route | Height chart has at most 500 points |
| Missing heights | Preview works and says heights are unavailable |

## 4.13 App: preview, drawing and hill warnings · AI draft (screens), You (`ClimbAnnouncer`)

**Screens:** route preview with coloured line, light icons, summary and height chart. Drag along the chart to move a marker on the map. A reverse button. A drawing screen where each tap adds a point and the server fills in the path.

**`ClimbAnnouncer.update(alongM)`** speaks 100 m before any uphill stretch of at least 100 m: "Uphill for 400 metres".

**Tests first**

| Test | Expect |
| --- | --- |
| Climb from 1,000 to 1,400 m, passing 900 m | "Uphill for 400 metres", once |
| Two climbs 30 m apart | One warning covering both |
| Climb at the very start | Mentioned at the start |
| Colours | Uphill and downhill differ by pattern or label too, for colour-blind runners |
| Preview screen | Says light and height data are estimates, and credits OpenStreetMap |
| Undo while drawing | Removes the last point |

## 4.14 Running a route as a group · You

The host picks a route. Every phone downloads the full line, turns, slopes and lights before the start.

**Tests first**

| Test | Expect |
| --- | --- |
| Someone has not finished downloading | The host sees who |
| Goes offline straight after the start | Turns, hills and off-route alerts all work |
| Host changes the route mid-run | Everyone gets it and hears "route changed" |
| Late joiner | Gets the route and starts from the nearest place on it |
| First guided run | Shows the warning that paths may be unsafe or closed |

## Gate

- [ ] Finish an unfamiliar route of at least 5 km without opening another map app.
- [ ] Repeat part of it in airplane mode: turns still work.
- [ ] A friend keeps moving, and you reach them using **Guide me**.
- [ ] Take a deliberate wrong turn: alert within about 15 seconds, and it gets you back.
- [ ] Count traffic lights by hand on three familiar routes: the preview finds at least 90%.
- [ ] The preview's hills match your legs on a route you know well.
- [ ] An out-and-back route works in both directions.
