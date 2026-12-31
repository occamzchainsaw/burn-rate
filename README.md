# Burn Rate

A personal expense and income tracker: a small server, and an app for Android,
Linux and Windows that also works without a connection to it.

```
burn-rate-app  ──►  burn-rate-core  ──HTTP──►  burn-rate-api  ──►  SQLite
 Flutter UI         API client, sync,          shelf server
                    money, summaries
                       │
                       └──►  SQLite on the device
        └──────────── burn-rate-shared ────────────┘
                 the types of the wire format
```

| Package | Contents |
|---|---|
| [burn-rate-shared](burn-rate-shared) | `TransactionType`, `parseDate`, `formatDate` |
| [burn-rate-api](burn-rate-api) | REST API, storage, daily backups, Docker image |
| [burn-rate-core](burn-rate-core) | API client, store on the device and sync, `MoneyFormat`, summaries |
| [burn-rate-app](burn-rate-app) | Flutter app |

## Checks

In `burn-rate-shared`, `burn-rate-api` and `burn-rate-core`:

```bash
dart pub get && dart analyze && dart test
```

In `burn-rate-app`:

```bash
flutter pub get && flutter analyze && flutter test
```
