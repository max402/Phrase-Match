# Phrase Match

## Requirements

- Java 25
- Node 24 (also pinned in `.nvmrc`)
- Docker with Compose, such as Rancher Desktop or Docker Desktop

## Start and stop

From the repository root, run:

```sh
scripts/start.sh
```

The command starts `postgres:18.7`, applies the Flyway migration, builds the server, and runs it in the foreground. PostgreSQL is published only on `127.0.0.1:5433` and uses the named volume `phrase_match_postgres_data`.

The server listens only on `127.0.0.1:8080`. Open `http://127.0.0.1:8080/api/health` to check the server and database. Press Ctrl+C to stop the server; the database container and its data remain running. Use `docker compose stop postgres` to stop the database without deleting its volume.

## Checks

Run all builds, tests, and linters with:

```sh
scripts/check.sh
```

The integration tests need a running Docker daemon. On macOS, `scripts/check.sh` defaults `TESTCONTAINERS_DOCKER_SOCKET_OVERRIDE` to `/var/run/docker.sock` for Rancher Desktop; set it yourself if your Docker setup requires a different value.

`contract/openapi.yaml` is the API contract, including `GET /api/health` and the `en`, `de`, and `ru` language codes.
