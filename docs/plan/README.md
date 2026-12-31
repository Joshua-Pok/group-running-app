# Group run app: implementation plan

This plan takes the app from an empty folder to a deployed, load-tested system in ten steps. It names every class, what each method must do, the tests to write first, and how you know each step is finished. It contains no implementation code. Writing that is your job.

## Files

Read `contracts.md` once before step 2. Everything else, read when you reach it.

| File | You end up with |
| --- | --- |
| `contracts.md` | Every message, table, key, topic and threshold in one place |
| `step-0-set-up.md` | Repo, automated tests, and proof that the risky phone features work |
| `step-1-record-a-run.md` | A solo running app that beats switching screens |
| `step-2-see-each-other.md` | Friends on one live map, with quick signals |
| `step-3-survive-bad-signal.md` | Zero lost points after a dead zone |
| `step-4-find-each-other.md` | Directions to a friend, route guidance, hills and traffic lights |
| `step-5-one-screen.md` | Heart rate zones and music |
| `step-6-talk-to-each-other.md` | Walkie-talkie |
| `step-7-process-the-stream.md` | Kafka, Flink, falling-behind alerts and run replay |
| `step-8-share-routes.md` | Community routes and full data deletion |
| `step-9-prove-it.md` | Load results, failure drills, AWS and a demo |

**If time runs short:** steps 0 to 3 plus step 9's load test already make a strong project. Next most valuable for interviews is step 7. Steps 5, 6 and 8 are the easiest to postpone.

## How to work through a task

Every task has the same parts:

- **Why:** the reason it exists. If you can't explain this in an interview, stop and work it out.
- **Build:** the class and its methods.
- **Tests first:** write these before the class exists.
- **Done when:** the acceptance criteria.

### The TDD loop

1. Pick the first test in the table. Write only that test.
2. Run it and watch it fail for the reason you expect. A test that has never failed proves nothing.
3. Write the least code that passes.
4. Run every test in the module.
5. Tidy names and duplication while the tests stay green.
6. Commit. Then take the next test.

Add your own test whenever you think "but what if...". When a real run exposes a bug, first write a test that reproduces it, then fix it.

### What kind of test to write

| Kind | Use it for | Speed | Tools |
| --- | --- | --- | --- |
| Unit | Pure logic: pace, routes, detectors, state machines | Milliseconds | JUnit 5 and AssertJ; Dart `test` |
| Property | Rules that hold for any input, such as "reversing a route twice changes nothing" | Fast | jqwik; hand-written random loops in Dart |
| Integration | Anything touching Postgres, Redis, Kafka or WebSocket | Seconds | Testcontainers with the real thing, not mocks |
| Widget | What a screen shows for a given state | Fast | `flutter_test` |
| Field | GPS, Bluetooth, microphone, screen lock | A real run | A phone and the checklist in each step |

Keep the clever logic in plain classes that take time and input as arguments. Never call the system clock inside them. That one rule makes almost everything here testable without waiting or mocking.

### Who writes it

Each task is marked:

- **You:** write it by hand. AI may review or explain, not author. These are what interviewers will ask about.
- **AI draft:** let AI write a first version from the task text. You still write or check the tests, and you must be able to explain the result.

### Finished means

A task is finished when all its tests pass locally and in the automated build, its "Done when" list is true, and you can answer: what breaks if I remove this?

A step is finished when its **gate** at the end of the file passes on real phones. Do not start the next step before that.

## Repo layout

One repo, so a change to a message updates both sides in one commit.

| Path | Holds |
| --- | --- |
| `server/common` | Plain Java: geometry, messages, detectors. No Spring, no Flink |
| `server/app-api` | Spring Boot REST service |
| `server/live-gateway` | Spring Boot WebSocket service |
| `server/stream-jobs` | Flink jobs (step 7) |
| `server/load-gen` | Simulated runners (step 9) |
| `app/lib/domain` | Plain Dart logic. No Flutter imports allowed |
| `app/lib/data` | Phone database, network, device plugins |
| `app/lib/ui` | Screens |
| `testdata` | JSON cases read by both the Java and Dart tests |
| `infra` | Docker Compose, Caddy, GraphHopper, Grafana, Terraform |
| `docs/decisions` | One short note per decision: what you chose, what you rejected, why |
| `docs/results` | Field test logs and load test numbers |

Use the Java package root `dev.grouprun`. "Group run" is a placeholder name throughout.

## Versions

Looked up on 31 December 2026. Pin them, and upgrade on purpose rather than by accident.

| Tool | Use | Note |
| --- | --- | --- |
| Java | 21 | GraphHopper needs 25, so it runs in its own container |
| Spring Boot | 4.2.x | Uses Jackson 3 (`tools.jackson` packages) and one starter per feature. Many online examples are for version 3 |
| Flink | 2.2.x | 2.4 is newer, but the JDBC connector only lists 2.1 and 2.2 |
| Flink Kafka connector | 5.0.0 | Lists Flink 2.1 and 2.2 |
| Flink JDBC connector | 4.1.0 | Lists Flink 2.1 and 2.2 |
| GraphHopper | 11.x | Your code only talks to it over HTTP |
| PostgreSQL | An image with both TimescaleDB and PostGIS | Check that both extensions load in task 2.1 |
| Flutter | Current stable | Pin it in the repo |

Phone plugins change quickly, so each one sits behind an interface you own. Suggested first choices: `geolocator` (location), `drift` (database), `maplibre_gl` (map), `flutter_tts` (speech), `universal_ble` (Bluetooth, BSD licence). `flutter_blue_plus` is popular, but newer versions use a custom licence, so read it first.

## Where this plan sharpens the spec

Working out the details exposed a few places where the obvious approach fails. Copy these into `docs/decisions` as you reach them, because each makes a good interview story.

| Topic | Obvious approach | What this plan does, and why |
| --- | --- | --- |
| Distance | Add up the gaps between GPS points | Use the phone's own speed reading. In a simulated 3 m/s run with 5 m GPS noise, adding up smoothed one-second hops read 1% to 40% too long depending on how the noise behaved. The speed method stayed within 1.3% |
| Confirmations | "Everything up to number N is saved" | Confirm exact ranges. After a dead zone the phone sends its newest point first so friends see it at once, which breaks "everything up to N" |
| Duplicate protection | Unique key that includes the capture time | Capture time can change between retries when the clock is corrected, which would let duplicates in. The key uses the run's start time instead |
| Late data in Flink | Wait 2 minutes for stragglers everywhere | A 2-minute wait would make falling-behind alerts 2 minutes late. Alerts act on each point at once; only the minute-by-minute stats wait |
| Ending a run | Refuse connections once a run ends | A runner still in a dead zone would lose their points. They can upload for 24 hours after the end |
| Joining | `POST /runs/{id}/members` with a code | Someone holding only a code doesn't know the run's ID, so joining is `POST /runs/join` |
| Point messages | Each point carries its run ID | The connection already belongs to one run, so a point cannot claim another |

## Spec coverage

| Spec feature | Tasks |
| --- | --- |
| Pace tracking | 1.1 to 1.14 |
| Group run, join, live map | 2.2 to 2.17 |
| Falling-behind alert | 7.3, 7.4, 7.8 |
| Quick signals | 2.12, 2.16 |
| Walkie-talkie | Step 6 |
| Route to another runner | 4.1, 4.2, 4.6 |
| Route guidance | 4.3 to 4.5, 4.7, 4.8, 4.14 |
| Hills and traffic lights | 4.9 to 4.13 |
| Heart rate zones | 5.1 to 5.5 |
| Music | 5.6 to 5.8 |
| Run replay | 7.9, 7.10 |
| Community routes | 8.1 to 8.5, 8.7 |
| Privacy and deletion | 2.7, 2.13, 5.5, 8.1, 8.6 |
| Hosting | 2.18, 9.7 |

| Spec target | Proved in |
| --- | --- |
| Point reaches a friend in under 1 second | 9.2 (simulated), 9.4 (real phones) |
| No points lost after a dead zone | 3.10 and the step 3 gate |
| No points lost when a broker dies | 7.12 |
| 10,000 simulated runners | 9.2 |
| Battery under 15% an hour | Step 1 gate, again at the step 6 gate |
| Distance within 2% | Step 1 gate |
| Signal delivered in under 2 seconds | Step 2 gate |
| Voice delay under 1 second | Step 6 gate |
| 90% of traffic lights found | Step 4 gate |
| Falling-behind alert in under 30 seconds | Step 7 gate |
