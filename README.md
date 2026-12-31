# Burn Rate

A personal expense and income tracker: a small server that owns the data, and
an app for Android, Linux and Windows.

```
burn-rate-app  ──►  burn-rate-core  ──HTTP──►  burn-rate-api  ──►  SQLite
 Flutter UI         API client,                shelf server
                    money, summaries
        └──────────── burn-rate-shared ────────────┘
                 the types of the wire format
```

| Package | Contents |
|---|---|
| [burn-rate-shared](burn-rate-shared) | `TransactionType`, `parseDate`, `formatDate` |
| [burn-rate-api](burn-rate-api) | REST API, storage, daily backups, Docker image |
| [burn-rate-core](burn-rate-core) | API client, `MoneyFormat`, category totals, monthly summaries |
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
