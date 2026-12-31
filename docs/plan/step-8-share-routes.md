# Step 8: Share routes

**Goal:** find a good route near you that someone else has run, without anyone giving away where they live.

**Decision still open in the spec:** who can see shared routes? This plan assumes everyone with an account on your server. Accounts need an invite code, so that means people you know, plus the people they invite. Opening it to strangers needs real moderation, which is more than 8.5 provides.

## 8.1 `RouteTrimmer` · You

**Why:** runs usually start and end at home. This is the most privacy-sensitive code in the project.

| Method | Does |
| --- | --- |
| `trim(line, metres)` | Cuts both ends, or refuses |

**The trap:** cutting 200 m of path is not enough if the runner first circles their block. Keep cutting until the new end is also at least 200 m in a straight line from the original one. Do the same for any later part of the route that passes back within 200 m of the original start or end: cut the route there if it is near an end, and warn the runner if it is in the middle.

**Tests first**

| Test | Expect |
| --- | --- |
| Straight 5 km | About 4.6 km left |
| Starts with laps around one block | Cut until 200 m away in a straight line |
| Loop that ends where it began | Neither new end is within 200 m of the start |
| 500 m route | `ROUTE_TOO_SHORT_TO_HIDE` |
| Laps of a running track | Refused, with the choice "this is a public place, share it all" |
| Passes home again halfway | A warning with a map before publishing |
| Property: any route that is accepted | Neither end is within 200 m of the original start or end |

## 8.2 `RoutePublisher` · You

| Method | Does |
| --- | --- |
| `preview(userId, routeId)` | Exactly what others will see |
| `publish(userId, routeId, details)` | Creates a **separate** public route from the trimmed line |
| `unpublish(userId, routeId)` | |

The copy is new, with its own ID, and its distance, climb, lights and turns are worked out again from the trimmed line. The original never leaves the owner's account.

**Tests first**

| Test | Expect |
| --- | --- |
| Every field of the public route | No original points, run ID, times or heart rate |
| The original's ID requested by someone else | Not found |
| Publish the same route twice | One public copy, updated |
| Someone else's route | Refused |
| Details | Name 3 to 80 characters, notes up to 1,000, shown as plain text only |
| Sharing whole route as a public place | Needs a clear second confirmation |
| Unpublish while a group is running it | Their copy keeps working |

## 8.3 `RouteSearch` · You

| Method | Does |
| --- | --- |
| `find(near, withinKm, minKm, maxKm, surface, page)` | Closest first, 20 a page |

**Tests first**

| Test | Expect |
| --- | --- |
| Routes 1, 5 and 30 km away, search within 10 km | Two, nearest first |
| Private routes | Never appear, even to their owner here |
| 4 to 6 km only | Both limits included |
| Two pages | No repeats, none missed |
| 10,000 routes | Under 200 ms, and the database plan shows it using the spatial index |
| Logs | Do not contain the searcher's exact location |

## 8.4 Saving and starting a run · AI draft

**Tests first**

| Test | Expect |
| --- | --- |
| Save twice | Saved once |
| Owner deletes a route you saved | It disappears, with a clear note |
| Start a group run from a route | Goes to the lobby with the route attached |
| Preview | Hills and traffic lights appear as in step 4 |

## 8.5 Reporting · AI draft

| Method | Does |
| --- | --- |
| `report(userId, routeId, reason)` | One per person per route |
| `hide(adminId, routeId)` | Removes it from search |

Reasons: unsafe, private property, shows someone's home, other. Three different reporters hide a route until you review it. "Shows someone's home" hides it at once.

**Tests first**

| Test | Expect |
| --- | --- |
| One person reports three times | Counts once |
| Someone who is not an admin calls `hide` | Refused |
| Hidden route already saved by others | No longer opens |

## 8.6 `DataEraser` · You

**Why:** the spec promises that runners can delete a run or their whole account. A promise like that needs a test that searches everywhere.

| Method | Does |
| --- | --- |
| `eraseFromRun(userId, runId)` | Their points, splits, stats and events from that run |
| `eraseAccount(userId)` | Everything, after asking for the password again |

| Where | What happens |
| --- | --- |
| Postgres | Deleted now |
| Redis | Deleted now |
| Kafka | Expires within 7 days. The app says so |
| Backups | Expire on your backup schedule. Say how long |
| Flink memory | Expires within 24 hours |
| Public routes | Deleted with the account |

**Tests first**

| Test | Expect |
| --- | --- |
| Erase an account, then search every table for its ID | Nothing. Read the list of tables from the database, so that a new table cannot be forgotten |
| Late Kafka points arrive after erasing | Not written back |
| Others' data from the same run | Untouched, and the replay works without that runner |
| Host erases their account mid-run | The host role passes on |
| Stops halfway | Safe to run again |
| Old login tokens | Stop working |

## 8.7 App: community tab · AI draft

List and map of nearby routes, filters, route page, publish flow with the trimmed preview, report button, delete buttons in settings.

**Tests first**

| Test | Expect |
| --- | --- |
| Publish flow | Always shows the trimmed map before the final button |
| Location permission refused | Can search by moving the map |
| No routes nearby | Suggests drawing or publishing the first |
| Delete account | Two steps, and lists what is removed and when |

## Gate

- [ ] A friend finds and runs a route you published.
- [ ] Someone who doesn't know your address studies your public routes and cannot work it out. Ask them to try.
- [ ] Delete a test account, and confirm with your own searches that nothing remains.
- [ ] Search feels instant with 10,000 generated routes.
