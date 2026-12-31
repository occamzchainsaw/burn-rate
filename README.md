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

## Install

1. The server: see [burn-rate-api](burn-rate-api#deploy-with-docker).
2. The app: get it from the
   [latest release](https://github.com/occamzchainsaw/burn-rate/releases/latest).
   `BurnRate.apk` is for Android. It asks for the address and the API key of the
   server at the first start.

On a computer, unpack the archive to a folder of yours and start `burn_rate_app`
in it. After that the app finds new versions by itself and installs them when you
click **Update**.

## Releases

Server and app have the same version number, which comes from the tag.

```
tag v0.3.0 ──►  tests  ──►  server image  ──►  ghcr.io, can be pulled at once
                       ──►  signed APK, tried on an emulated phone  ──┐
                       ──►  Linux and Windows builds, each tried    ──┤
                                                                      ▼
                                       draft release  ──you publish it──►  the apps offer the update
```

1. Make a tag on `main`:

   ```bash
   git tag v0.3.0 && git push origin v0.3.0
   ```

2. Wait until [the build](https://github.com/occamzchainsaw/burn-rate/actions)
   is done.
3. If the middle number went up, the server has to be updated first, with
   `docker compose pull && docker compose up -d`.
4. Publish the draft on the
   [releases page](https://github.com/occamzchainsaw/burn-rate/releases).

Use a higher middle number when the app needs something new from the server, and
raise `apiVersion` in [burn-rate-shared](burn-rate-shared). An app then says
that the server is too old instead of failing in other ways.

### Once, before the first release

Android only installs an update that is signed with the same key as the app that
is already there. This makes the key. It asks for a password:

```bash
keytool -genkeypair -keystore release.keystore -alias app -keyalg RSA -keysize 4096 -validity 10000 -dname "CN=Burn Rate"
```

Keep the file and the password somewhere safe, outside of the repository.
GitHub never shows a secret again, and without the key every phone has to
uninstall the app, with the entries that aren't synced yet, to get a new version.

Add two secrets under
[Settings → Secrets and variables → Actions](https://github.com/occamzchainsaw/burn-rate/settings/secrets/actions):

| Secret | |
|---|---|
| `ANDROID_KEYSTORE` | the file as text, see below |
| `ANDROID_KEYSTORE_PASSWORD` | the password |

On Linux:

```bash
base64 -w0 release.keystore
```

In PowerShell, which puts it in the clipboard:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("$PWD\release.keystore")) | Set-Clipboard
```

After the first release, make the server image public: on the
[package's page](https://github.com/users/occamzchainsaw/packages/container/package/burn-rate),
Package settings → Change visibility. GitHub makes it private at first, and the
server couldn't pull it without a login.

## Checks

GitHub runs all of this for each pull request, and builds everything.

In `burn-rate-shared`, `burn-rate-api` and `burn-rate-core`:

```bash
dart pub get && dart analyze && dart test
```

In `burn-rate-app`:

```bash
flutter pub get && flutter analyze && flutter test
```
