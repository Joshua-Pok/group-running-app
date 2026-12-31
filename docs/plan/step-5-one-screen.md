# Step 5: Stay on one screen

**Goal:** heart rate zones and music controls on the run screen, so you never switch apps.

**Buy:** any chest strap or armband that lists standard Bluetooth heart rate support. Avoid ones that only work with their own app.

## 5.1 `HeartRateParser` · You

**Why:** the strap sends a few raw bytes. The first byte says how to read the rest.

| Method | Does |
| --- | --- |
| `parse(bytes)` | Returns beats per minute, skin contact (yes, no or unknown) and beat gaps, or nothing if the data is broken |

First byte, from the lowest bit: bit 0 means the rate uses two bytes instead of one, bits 1 and 2 describe skin contact, bit 3 means energy data follows, bit 4 means beat gaps follow in units of 1/1024 of a second. Two-byte values are little-endian.

**Tests first**

| Test | Bytes (hex) | Expect |
| --- | --- | --- |
| One-byte rate | `00 48` | 72 |
| Two-byte rate | `01 2C 01` | 300 |
| Contact and one beat gap | `16 48 00 04` | 72, contact yes, gap 1,000 ms |
| Contact lost | `04 00` | 0, contact no |
| Empty, or cut short | (none), `01 48` | Nothing, no crash |

## 5.2 `HeartRateSource` · You

| Method | Does |
| --- | --- |
| `scan()` | Nearby straps |
| `connect(device)` | Remembers it for next time |
| `readings()` | Stream of readings |
| `state` | Searching, connected, lost |

Build a fake that plays a recorded file, and a real one. On iPhone, turn on background Bluetooth.

**Tests first**

| Test | Expect |
| --- | --- |
| Strap drops for 20 s | Reconnects by itself |
| Two straps nearby at a race | Only the remembered one connects |
| Bluetooth off | A clear message, and the run continues |
| No strap | Everything else works as in step 4 |

## 5.3 `HeartRateSmoother` · You

| Method | Does |
| --- | --- |
| `add(time, reading)` | Middle value of the last 5 seconds, or nothing |

Ignore readings outside 30 to 230, and any with no skin contact.

**Tests first**

| Test | Expect |
| --- | --- |
| 140, 141, 220, 142, 141 | 141 |
| Nothing for 10 s | No value, shown as "--", never the last known number |
| 0 with no contact | Ignored |

## 5.4 `HeartRateZones` and zone prompts · You

| Method | Does |
| --- | --- |
| `HeartRateZones.fromMax(maxHr)` | Zones start at 50, 60, 70, 80 and 90% of the maximum |
| `HeartRateZones.custom(limits)` | Five starting values, rising |
| `zoneOf(rate)` | 0 to 5 |
| `ZoneCoach.add(time, rate)` | Uses `BandMonitor` with a 15 s hold and 60 s gap |

**Tests first**

| Test | Expect |
| --- | --- |
| Maximum 190 | Zones start at 95, 114, 133, 152 and 171 |
| 113, 114, 132, 133 | Zones 1, 2, 2, 3 |
| Target zone 2, rate 140 for 15 s | "Zone 3, ease off" |
| Target zone 2, rate 110 for 15 s | "Zone 1, pick it up" |
| Still too high | Repeats after 60 s, not sooner |
| Strap lost while too high | No prompt |
| Paused at a light | No "pick it up" |
| Pace target and zone target together | The app allows only one, and says why |
| Limits not rising | Refused |

The app shows zones as a training guide, not medical advice.

## 5.5 Sharing heart rate · You

**Why:** heart rate is private by default, and the server must enforce that. Hiding it on the friend's screen is not enough.

| Method | Does |
| --- | --- |
| `PositionRedactor.forGroup(point, membership)` | Removes heart rate unless this runner turned on sharing for this run |

**Tests first**

| Test | Expect |
| --- | --- |
| Sharing off | Friends' messages do not contain the field at all |
| Turned on mid-run | Shared from then on, not before |
| Turned off mid-run | Stops within one update, and is gone from Redis |
| Every later way out (track, replay, stats) | Follows the same rule. Add a test here whenever you add an endpoint |

## 5.6 `MusicController` · You (interface), AI draft (platform parts)

| Method | Does |
| --- | --- |
| `nowPlaying()` | Stream of title, artist and whether it is playing |
| `play()`, `pause()`, `next()`, `previous()` | |
| `availability()` | Ready, needs permission, needs an app, or not supported |

**Tests first** (shared by every version)

| Test | Expect |
| --- | --- |
| Nothing is playing | A tidy empty state |
| Permission taken away mid-run | Controls explain it, and the run continues |
| Button pressed twice quickly | One skip, not two |
| The music app crashes | No effect on the run |

## 5.7 Android music · AI draft

Use Android's media sessions through a notification listener, which the runner approves once in settings. Explain why before sending them there: the app reads what is playing and nothing else. Never read or store any other notification.

**Done when**

- Spotify and one other player can be controlled.
- Refusing permission hides the controls and breaks nothing.

## 5.8 iPhone music · AI draft

Two versions behind the same interface: Spotify through its iOS SDK, and Apple Music through Apple's own framework. The runner picks one.

A new Spotify developer app allows five approved users and needs a Premium account, so check the current rules before starting.

**Done when**

- Play, pause and skip work during a locked-screen run and after a phone call.
- Anyone outside the five users sees a short explanation instead of an error.

## 5.9 Run screen layout · AI draft

Map on top, pace and zone in the middle, music below. Signals must stay easy to reach.

**Tests first**

| Test | Expect |
| --- | --- |
| Smallest supported phone, largest text | Pace, zone and help button all visible |
| Zone colour | Always with the number too |
| No strap and no music | The space goes to the map |

## Gate

- [ ] A 40-minute zone 2 run without leaving the app.
- [ ] Prompts match the strap's own app, checked at five moments.
- [ ] Take the strap off for a minute: "--" is shown and no false prompts play.
- [ ] A friend's phone never receives your heart rate while sharing is off. Check the actual messages.
- [ ] Skip a song ten times mid-run with no effect on tracking.
