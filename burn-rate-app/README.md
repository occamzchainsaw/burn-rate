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
| Linux | `libgtk-3-dev`, `libsecret-1-dev`, and a keyring service such as gnome-keyring to run |
| Windows | Visual Studio Build Tools with the C++ ATL component |

## Structure

| File | |
|---|---|
| `lib/src/app.dart` | creates the client and the ledger, switches connections |
| `lib/src/connection.dart` | server address and API key, kept in secure storage |
| `lib/src/ledger.dart` | the state: categories and one month of transactions |
| `lib/src/*_page.dart` | one file per screen |

`Ledger` is a `ChangeNotifier`. Pages listen to it and call its methods. It
sends every change to the server and then loads the month again.

The tests run the pages against the real API handlers with in-memory storage.
