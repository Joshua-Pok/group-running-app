# Step 0: Set up, and test the risky parts first

**Goal:** an empty app on a real phone, tests running automatically on every push, and proof that the four phone features most likely to sink the project actually work.

The spikes in 0.4 to 0.6 are throwaway experiments. Skip TDD for them, write the ugliest code that answers the question, record the answer, then delete the code.

## 0.1 Create the repo · AI draft

**Build**

- The folders in the README's layout, with `server` as one Gradle build of several modules and `app` as a Flutter project.
- A Gradle version catalog holding every Java version number in one file.
- A `.gitignore` covering build output, `.env` files, signing keys and map data.
- `docs/decisions/0001-one-repo.md` as your first decision note.

**Tests first**

| Test | Expect |
| --- | --- |
| One trivial test in `server/common` | Passes from the command line |
| One trivial test in `app/test` | Passes from the command line |
| A test that scans `app/lib/domain` for Flutter imports | Fails if you add one, passes when you remove it |

**Done when**

- A fresh clone builds and tests with one documented command for each side.
- No secret is in the repo's history.

## 0.2 Run tests on every push · AI draft

**Why:** TDD only works if "the tests pass" means the same thing everywhere.

**Build:** one workflow with three jobs: server tests, app tests with static analysis, and formatting checks. Protect the main branch so that a red build cannot merge.

**Done when**

- A pull request with a failing test is blocked.
- Test results are readable without digging through logs.

## 0.3 Put an app on a real phone · You

**Build:** the default Flutter app installed on an Android phone over USB, then the same app on an iPhone through a cloud build and TestFlight.

The iPhone half needs the paid Apple membership. You can delay it until just before 1.13, but not past it: background tracking is the biggest iPhone risk, and finding out late is expensive.

**Done when**

- A code change reaches the Android phone in one command.
- A push to a release branch produces an iPhone build, or a dated note says when you will do this.

## 0.4 Spike: does location survive a locked screen? · You

**The question:** with the phone locked in a pocket for 60 minutes, does the app still receive a fix every second?

**Try**

1. Record fixes to a file using your first-choice location plugin.
2. On Android, use a location foreground service started while the app is on screen.
3. On iPhone, allow background location updates and also hold a background activity session. If the plugin has no such session, add a tiny Swift channel that starts and stops one.
4. Walk for 60 minutes with music playing and the screen locked.

**Write down for each phone:** fixes received, longest gap, battery used, phone model and system version.

**Done when**

- The longest gap is under 5 seconds on Android, and on iPhone if you have it.
- If a plugin failed, the note says which one replaced it and why.

## 0.5 Spike: can it speak while locked? · You

**The question:** with the screen locked and music playing, does a spoken prompt play, and does the music dip and come back?

**Try:** speak a sentence every 60 seconds for 15 minutes, locked, with Spotify playing. On iPhone, turn on the background audio mode and use an audio session that mixes with and lowers other audio. A session that does not mix can be refused when the app is in the background.

**Watch for:** speech that waits until you unlock the phone. If the system speech engine does this on iPhone, try generating the speech to a sound file and playing that.

**Done when** 15 out of 15 prompts play on time while locked.

## 0.6 Spike: does the map draw what you need? · You

**The question:** can the map plugin draw a line whose colour changes along its length, move five markers every second smoothly, and use your chosen tile provider's style?

**Done when**

- All three work on a real phone without visible stutter.
- A decision note names the tile provider, its free limits, its rules on saved maps and the attribution it requires. This settles an open question in the spec.

## 0.7 Shared test cases · You

**Why:** distance, route progress and off-route logic will exist in both Dart and Java. Shared cases stop them drifting apart.

**Build:** `testdata/geo.json`, holding a list of cases with a name, two points, the expected distance and the expected direction. Then a small loader on each side.

**Starting cases** (Earth radius 6,371,008.8 m)

| From | To | Distance | Direction |
| --- | --- | --- | --- |
| (0, 0) | (0, 0.001) | 111.195 m | 90° |
| (60, 0) | (60, 0.001) | 55.598 m | About 90° |
| (0, 0) | (0.001, 0) | 111.195 m | 0° |
| (0, 0) | (-0.001, -0.001) | About 157.25 m | 225° |
| Any point | Itself | 0 | Any value, but not an error |

**Done when** both loaders read the file, and a deliberately wrong expected value fails on both sides.

## Gate

- [ ] A red test blocks a merge.
- [ ] The app runs on at least one real phone.
- [ ] Locked-screen location works for 60 minutes.
- [ ] Locked-screen speech works for 15 minutes.
- [ ] The tile provider is chosen and written down.
- [ ] All spike code is deleted.
