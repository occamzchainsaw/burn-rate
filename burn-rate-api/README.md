# burn_rate_api

REST API for Burn Rate, storing its data in SQLite.

## Run locally

```bash
BURN_RATE_API_KEY='dev-key-not-secret-0000000000000' dart run bin/server.dart
```

| Variable | Default | |
|---|---|---|
| `BURN_RATE_API_KEY` | required | at least 32 characters |
| `BURN_RATE_DB` | `burn_rate.db` | database file, or `:memory:` |
| `BURN_RATE_BACKUP_DIR` | none | turns on daily backups, the newest 30 are kept |
| `PORT` | `8080` | |

To try the Docker image without a release, build it in the repository root:

```bash
docker build -f burn-rate-api/Dockerfile -t ghcr.io/occamzchainsaw/burn-rate . && docker compose up -d
```

## Deploy with Docker

The server needs only [compose.yaml](../compose.yaml), in a folder of its own,
and a file `.env` next to it:

```bash
mkdir burn-rate && cd burn-rate && curl -fsSLO https://raw.githubusercontent.com/occamzchainsaw/burn-rate/main/compose.yaml
```

Create the API key. The app asks for the same key.

```bash
echo "BURN_RATE_API_KEY=$(openssl rand -hex 32)" > .env && chmod 600 .env
```

Start it:

```bash
docker compose up -d
```

Update it:

```bash
docker compose pull && docker compose up -d
```

The container restarts with Docker and keeps its data in the volume
`burn-rate_data`. It listens on `127.0.0.1:8080` only. To use another port on
the server, add `BURN_RATE_PORT=<port>` to `.env`.

### Access from other devices

The API itself speaks plain HTTP, so don't open its port to the network.
With [Tailscale](https://tailscale.com/docs/reference/tailscale-cli/serve) on
the server, this makes it available over HTTPS to your own devices only:

```bash
sudo tailscale serve --bg --https=8444 8080
```

The address for the app is then `https://<server>.<tailnet>.ts.net:8444`.

`sudo tailscale serve status` shows what else the server offers. The command
replaces whatever already uses the same port. Avoid 443, 8443 and 10000: those
are the ports that `tailscale funnel` can open to the whole internet.

### Backups

The server writes one backup a day to `/data/backups` in the volume. They are
on the same disk as the database, so copy them somewhere else regularly:

```bash
docker compose cp api:/data/backups ./backups
```

To restore one, stop the server, copy the backup over the database and start
the server again:

```bash
docker compose down
```

```bash
docker run --rm -u 1000 -v burn-rate_data:/data alpine cp /data/backups/burn_rate-2026-12-31.db /data/burn_rate.db
```

```bash
docker compose up -d
```

The apps notice that the server went back to an older state. They stop syncing
and ask whether to upload their own copy or to take over the server's.

### Going back to an older version

Before a new version changes the structure of the database, it saves a copy as
`/data/backups/burn_rate-schema-<n>.db`, and never deletes it. An older version
refuses to open the changed database. To go back, restore that copy as above,
and add the older version to `.env` before the last step:

```bash
echo "BURN_RATE_VERSION=0.3.0" >> .env
```

Entries that were synced since then are missing in the copy. Let an app that
still has them upload its own.

## API

All routes except `GET /health` need `Authorization: Bearer <key>`.
Errors are `{"error": "..."}`.

| Route | |
|---|---|
| `GET /api/v1/categories` | filter: `type` |
| `POST /api/v1/categories` | `{name, type}` |
| `GET`, `PUT`, `DELETE /api/v1/categories/<id>` | |
| `GET /api/v1/transactions` | filters: `from`, `to` (inclusive), `type`, `categoryId`; oldest first |
| `POST /api/v1/transactions` | `{type, amount, currency, categoryId, date, note?}` |
| `GET`, `PUT`, `DELETE /api/v1/transactions/<id>` | |
| `GET /api/v1/snapshot` | everything at once, for clients with their own copy |

- Every answer has the header `burn-rate-api-version`. Apps that need a newer
  one say so.
- `type` is `expense` or `income`. A transaction and its category have the same type.
- `amount` is a positive integer in the currency's minor units: `4599` PLN is 45.99 zł.
- `date` is `YYYY-MM-DD`.
- `PUT` creates the item if there is none with that id, which must be a
  lower-case UUID. Clients that make up their own ids can repeat a request
  without creating duplicates.
- The snapshot has a `databaseId` and a `revision` that goes up with every
  change, and both are its `ETag`. With `If-None-Match` the answer is 304 while
  nothing has changed.
- Category names are at most 50 characters and unique per type, ignoring case.
- 409: the name is taken, or the category can't be deleted or change its type
  because transactions use it.
