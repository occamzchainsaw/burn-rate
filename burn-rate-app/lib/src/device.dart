import 'package:burn_rate_core/burn_rate_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

bool get isAndroid => defaultTargetPlatform == TargetPlatform.android;

/// How texts call the device that the app runs on
String get deviceName => isAndroid ? 'phone' : 'computer';

/// Today's calendar date, as transactions store it
DateTime today() {
  final now = DateTime.now();
  return DateTime.utc(now.year, now.month, now.day);
}

bool isToday(DateTime date) => date == today();

/// The same file for the app, the quick-add pop-up and the background sync
Future<LocalStore> openStore() async {
  final directory = await getApplicationSupportDirectory();
  return LocalStore.open('${directory.path}/burn_rate.db');
}

enum TileOffer {
  /// The user said yes or no.
  answered,
  alreadyThere,

  /// Before Android 13 only the user can add tiles.
  unsupported,
}

/// Things that only the Kotlin side of the Android app can do
abstract final class AndroidHost {
  static const _channel = MethodChannel('burn_rate/host');

  /// Has Android ask the user whether to add the quick-add tile.
  static Future<TileOffer> offerTile() async => TileOffer.values.byName(
    (await _channel.invokeMethod<String>('offerTile'))!,
  );

  /// Hands a downloaded APK to Android's installer, which asks the user.
  static Future<void> installApk(String path) =>
      _channel.invokeMethod<void>('installApk', path);

  /// Closes the quick-add pop-up. [message] stays visible for a moment.
  static Future<void> closeQuickAdd({String? message}) =>
      _channel.invokeMethod<void>('closeQuickAdd', message);
}
