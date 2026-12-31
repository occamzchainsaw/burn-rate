# burn_rate_app

Flutter app for Android, Linux and Windows. It needs a running
[burn-rate-api](../burn-rate-api) and asks for its address and API key at the
first start.

```bash
flutter run
```

```bash
flutter build apk
```

| Building for | Needs |
|---|---|
| Android | JDK 17 or newer, Android SDK |
| Linux | `libgtk-3-dev`, `libsecret-1-dev`, and a keyring service such as gnome-keyring to run |
| Windows | Visual Studio Build Tools with the C++ ATL component |

## Structure

| File | |
|---|---|
| `lib/main.dart` | the entry points: the app, and `quickAdd` for the pop-up |
| `lib/src/app.dart` | creates the client and the ledger, decides when to sync |
| `lib/src/connection.dart` | server address and API key, kept in secure storage |
| `lib/src/ledger.dart` | the state: categories, the shown transactions, the filter, sync |
| `lib/src/*_page.dart` | one file per screen |
| `lib/src/transaction_sheet.dart` | the form to add and edit, also in the pop-up |
| `lib/src/filter_sheet.dart` | the filter by dates and categories |
| `lib/src/theme.dart` | colours, font and shapes |
| `lib/src/background_sync.dart` | sync on Android while the app is closed |
| `lib/src/updater.dart` | looks for a newer release |
| `lib/src/device.dart` | calls to the Kotlin side |

`Ledger` is a `ChangeNotifier`. Pages listen to it and call its methods. It
writes every change to `LocalStore` of [burn-rate-core](../burn-rate-core) and
reads the screen's data from there, so the server is never needed for that.

## Sync

```
save ──►  LocalStore  ◄──►  Syncer  ◄──HTTP──►  server
          (SQLite file)       ▲
                              │ started by the app or by Android
```

- The app syncs at its start, after each change, when it comes back to the
  front, and every minute while it is open. On Android also when the network
  changes, for example when Tailscale connects.
- When it is closed, Android starts a sync about every 15 minutes. That is the
  shortest interval it allows, and it can be longer to save battery.
- When two devices changed the same entry, the last one to sync wins.
- When the server has another database or an older one, such as a restored
  backup, the app asks which side to keep.

## Quick add on Android

```
QuickAddTile.kt  ──►  QuickAddActivity.kt  ──►  quickAdd() in lib/main.dart
 the tile              a see-through window      the same form as in the app
```

The pop-up runs in its own Flutter engine and doesn't start the app. It writes
to the same SQLite file and leaves the sync to Android.

## Updates

```
Updater  ──►  api.github.com, latest release  ──►  newer?  ──►  "Version 0.4.0 is available"
                                                                   │ Update
                        Android's installer  ◄──  BurnRate.apk  ◄──┘
```

The app asks at its start and then every 6 hours at most. The version comes from
`--dart-define=APP_VERSION`, which only the build on GitHub sets. An app built
from the source code never looks for updates.

At the first update Android asks whether Burn Rate may install apps. It refuses
an APK that is signed with another key, so a self-built app has to be uninstalled
before a released one can be installed.

## Tests

They run the pages against the real API on an in-memory database.

## Font

[Google Sans Flex](https://fonts.google.com/specimen/Google+Sans+Flex), under
the [SIL Open Font License](assets/fonts/OFL.txt). The files in `assets/fonts`
are fixed weights with only the Latin letters.
