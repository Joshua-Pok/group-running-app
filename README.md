# Group run app

A phone app that keeps a running group together: everyone sees everyone live, and anyone can get directions to anyone else.

**Status:** project setup. No features yet.

## What you need

- Docker
- Java 21
- Flutter 3.50.4, plus the Android SDK to run on a phone

## Get started

```sh
make setup   # once: creates infra/.env and turns on the pre-commit hook
make up      # builds and starts everything
curl http://localhost:8080/api/health
```

To run a service from your editor or terminal instead, start only the databases:

```sh
make deps
cd server && ./gradlew :app-api:bootRun
```

Run `make` to see every command.

| Service | Address on this machine |
| --- | --- |
| Caddy, the front door | `localhost:8080` |
| `app-api` with `bootRun` | `localhost:8081` |
| `live-gateway` with `bootRun` | `localhost:8082` |
| Postgres | `localhost:5433` |
| Redis | `localhost:6380` |

## Tests and checks

| Command | Does |
| --- | --- |
| `make test` | All tests. The server tests need Docker |
| `make lint` | Formatting, Error Prone and Dart analysis |
| `make format` | Fixes formatting |

## Where things are

| Path | Holds |
| --- | --- |
| `server` | Java services |
| `app` | Flutter app |
| `infra` | Docker Compose and Caddy |
| `testdata` | Test cases shared by Java and Dart |
| `docs/plan` | [Plan](docs/plan/README.md), [spec](docs/plan/group-run-app-spec-and-plan.md) and [contracts](docs/plan/contracts.md) |
| `docs/decisions` | Why things are the way they are |
