# Step 9: Prove it

**Goal:** real numbers, a live deployment, and a two-minute story you can tell in an interview.

Do 9.1 and 9.2 even if you skipped steps 5, 6 or 8.

## 9.1 Measurements and dashboards · You (choices), AI draft (setup)

**Build:** Prometheus and Grafana in Compose, with one dashboard you can read in ten seconds.

| Measurement | Why it matters |
| --- | --- |
| Live connections, and runs in progress | Load |
| Time from receiving a point to sending it to friends | The number that matters most |
| Time from receiving a point to confirming it | Health of storage |
| Points received, stored, repeated and rejected by reason | Correctness |
| Connections closed, by code | Phones in trouble |
| Waiting messages per connection, largest | Slow listeners |
| Kafka delay per reader, Flink checkpoint time | Falling behind |
| Voice requests granted and denied, chunks dropped | Step 6 |

Never use run or user IDs as labels. With thousands of runners, that alone can bring Prometheus down.

**Tests first**

| Test | Expect |
| --- | --- |
| Send 100 points with 10 repeats | Counters say so exactly |
| Metrics page | Contains no IDs, names or places, and is not public |

**Done when** three alerts work, each tested by causing the problem: confirmations stopped, Kafka delay over 60 s, disk nearly full.

## 9.2 Load generator · You

**Build** in `server/load-gen`:

| Class and method | Does |
| --- | --- |
| `SimulatedRunner.run()` | Logs in, joins, sends one point a second from a recorded run, checks confirmations and receives friends' positions |
| `Scenario` | Number of runners, group size, ramp-up, length, how often connections drop |
| `LatencyRecorder.record(ms)` | Keeps the full spread, not just an average |
| `LossChecker.compare()` | What each runner sent against `RunCompleteness` |
| `Report.write()` | Settings, machine, version, results |

Sender and receiver live in one process, so both use one clock and the timing is honest. Run the generator on a different machine from the server for final numbers.

**The trap:** if the generator waits for each reply before sending the next point, it slows down with the server and hides the delay. Send on a fixed schedule, and measure from when a point **should** have been sent.

**Tests first**

| Test | Expect |
| --- | --- |
| A fake server that pauses for 5 s | The report shows the pause in its slowest results |
| A fake server that drops 1 in 1,000 | `LossChecker` finds exactly those |
| Runners start | Spread across the second, not all at once |
| Same random seed | Same scenario |

**Runs to record**

| Runners | Points in each second | Positions out each second |
| --- | --- | --- |
| 100 | 100 | 400 |
| 1,000 | 1,000 | 4,000 |
| 5,000 | 5,000 | 20,000 |
| 10,000 | 10,000 | 40,000 |

Hold each for 15 minutes. Then run 1,000 for four hours, which finds slow leaks.

**Pass at a level** means 95% of positions delivered within 1 second, 0 missing, and no growing queues. Whatever level you reach is your honest number. A clear explanation of what stopped you at 6,000 is worth more than a vague claim of 10,000.

## 9.3 Find and fix one bottleneck · You

Pick the first thing that breaks. Then record:

1. What the graphs showed.
2. What you guessed.
3. How you tested the guess, one change at a time.
4. Before and after numbers.

Likely candidates: writing points one by one instead of in batches, JSON work repeated for each friend, too few database connections, too many open files, memory clean-up pauses.

**Done when** `docs/results/bottleneck-1.md` tells that story in one page. It is probably your strongest interview answer.

## 9.4 Real phones · You

Simulated delay skips mobile networks and phone screens. Log when each point was sent and shown on two real phones, corrected by `TimeSync`, for 30 minutes on mobile data.

**Done when** the median, 95th and 99th percentiles are recorded, along with the clock error bound from `TimeSync`.

## 9.5 Failure drills · You

Write what you expect first, then break it under a load of 1,000 runners.

| Break this | Expect |
| --- | --- |
| Kill one gateway of two | Phones reconnect to the other within 30 s, 0 missing |
| Restart Redis | Short freeze, markers return, 0 missing |
| Stop Postgres for 2 minutes | Live map works, stored later, 0 missing |
| Kill one Kafka broker | 0 missing |
| Kill Flink | Alerts pause, tracks catch up |
| Stop GraphHopper | Directions show an error, everything else works |
| Fill the disk | An alert fires before anything fails |

**Done when** each has: expected, actual, recovery time, and what you changed. Surprises are the best part. Keep them.

## 9.6 Security check · You

| Check | Expect |
| --- | --- |
| Every REST call without a token | 401, apart from register, login, refresh and health |
| Every call with another user's IDs | Refused. Generate this test from the list of endpoints, so that new ones are covered |
| Scan for secrets in the repo and images | None |
| Scan dependencies for known problems | None serious, or a dated note |
| Search all logs from a run | No tokens, passwords, exact positions or heart rates |

## 9.7 Deploy to AWS · You (design), AI draft (Terraform)

Start with one EC2 server running the same Compose file. Move to managed services only if you want that experience, because managed Kafka costs money even when idle.

**Build:** Terraform for the server, storage, network rules, address and a monthly budget alert. HTTPS through Caddy. Automatic deployment from the main branch.

**Before you create anything:** price the server size your load test says you need using the AWS calculator, and set the budget alert first.

**Done when**

- Everything can be created and destroyed with one command each.
- Only the web port is public. You reach the server without opening SSH to the world.
- A new version deploys with phones reconnecting by themselves, 0 missing.
- You have restored last night's backup onto a fresh server and timed it.
- The bill after a week matches your estimate.

## 9.8 Make it easy to understand · You

**README, in this order:** two-minute video, one sentence on the problem, architecture picture, measured results, how to run it, what you would do differently.

**Design document**, two to three pages: goals, what you left out, the live path and the stored path, the promise about lost points, how late data is handled, what fails and how, and options you rejected. Say plainly that Flink is more than five friends need, and why you used it anyway.

**Demo video**

| Time | Show |
| --- | --- |
| 0:00 | The problem: a group splitting up on a run |
| 0:15 | Real run: live map, "Sam is 160 metres back", **Guide me** |
| 0:50 | Walkie-talkie or a quick signal |
| 1:05 | Kill a Kafka broker under load, then the check showing 0 missing |
| 1:35 | Run replay |
| 1:50 | Results and where to read more |

Get your friends' agreement before showing them or their routes, and don't film anyone's home.

**Done when** someone who has never seen the project can start it locally in 15 minutes using only the README.

## 9.9 Turn it into resume lines · You

Fill the blanks only with numbers from `docs/results`.

- Built a live group running app for iPhone and Android with a Java, Spring Boot, Kafka and Flink backend, used on __ real group runs by __ people.
- Delivered positions to group members in __ ms (95th percentile) with __ simulated runners sending __ updates a second.
- Designed a store-and-resend protocol that lost 0 of __ points across __ injected failures, including Kafka broker loss.
- Raised capacity from __ to __ runners by finding and fixing __.

**Practise answering**

1. What happens to a point from the moment the phone records it? What if the network drops at each stage?
2. Why both Redis and Kafka?
3. How do you know nothing was lost?
4. What does "exactly once" mean here, and what do you really have?
5. How do you stop two people talking at once, across two servers?
6. Why do three jobs treat late data differently?
7. What would change for a million runners?
8. What did you get wrong the first time?

## Final gate

- [ ] Someone else can run the project from the README.
- [ ] Every number in the README links to a results file.
- [ ] The deployed version has survived a real group run.
- [ ] You can explain every class marked **You** without opening it.
- [ ] You still use it for your own runs.
