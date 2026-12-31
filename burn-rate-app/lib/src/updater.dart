import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'device.dart';

/// Set when GitHub builds a release. Empty in a build from the source code,
/// which can't be replaced by a release.
const appVersion = String.fromEnvironment('APP_VERSION');

class Release {
  const Release({required this.version, required this.page, this.apk});

  final String version;

  /// Where the files can be downloaded by hand
  final Uri page;

  final Uri? apk;
}

/// Looks on GitHub for a newer version of the app. On Android it also installs
/// it. On a computer it opens the download page.
class Updater extends ChangeNotifier {
  Updater({
    this.current = appVersion,
    http.Client? httpClient,
    this._cacheDirectory = getApplicationCacheDirectory,
    this._openInstaller = AndroidHost.installApk,
    this._openPage = launchUrl,
  }) : _http = httpClient ?? http.Client();

  /// The test on GitHub puts its own server here.
  static final _latest = Uri.parse(
    const String.fromEnvironment(
      'UPDATE_FEED',
      defaultValue: 'https://api.github.com/repos/occamzchainsaw/burn-rate/releases/latest',
    ),
  );

  /// The version that is running, or empty if it can't be updated
  final String current;
  final http.Client _http;
  final Future<Directory> Function() _cacheDirectory;
  final Future<void> Function(String path) _openInstaller;
  final Future<bool> Function(Uri page) _openPage;

  /// The newer release that was found
  Release? get available => _available;
  Release? _available;

  bool get isChecking => _isChecking;
  bool _isChecking = false;

  /// When GitHub last answered
  DateTime? get checkedAt => _checkedAt;
  DateTime? _checkedAt;
  DateTime? _triedAt;

  /// From 0 to 1 during the download, otherwise null
  double? get progress => _progress;
  double? _progress;

  /// Why the last check or download failed
  Object? get error => _error;
  Object? _error;

  bool _isDisposed = false;

  void _notify() {
    if (!_isDisposed) notifyListeners();
  }

  /// Checks a few times a day at most.
  Future<void> checkIfDue() async {
    final last = _triedAt;
    if (last != null &&
        DateTime.now().difference(last) < const Duration(hours: 6)) {
      return;
    }
    await check();
  }

  Future<void> check() async {
    if (current.isEmpty || _isChecking || _progress != null) return;
    _isChecking = true;
    _triedAt = DateTime.now();
    _error = null;
    _notify();
    try {
      final found = await _findLatest();
      // GitHub shows a release before all of its files are there.
      final canInstall = found != null && (found.apk != null || !isAndroid);
      _available = canInstall && isNewer(found.version, than: current)
          ? found
          : null;
      _checkedAt = DateTime.now();
      if (_available == null && isAndroid) await _deleteDownloads();
    } on Exception catch (e) {
      _error = e;
    }
    _isChecking = false;
    _notify();
  }

  Future<Release?> _findLatest() async {
    final response = await _http
        .get(_latest)
        .timeout(const Duration(seconds: 15));
    // There is no release yet.
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw HttpException('GitHub answered with ${response.statusCode}');
    }
    final json = jsonDecode(response.body) as Map<String, dynamic>;
    Uri? apk;
    for (final asset in json['assets'] as List) {
      final {'name': String name, 'browser_download_url': String url} =
          asset as Map<String, dynamic>;
      if (name.endsWith('.apk')) apk = Uri.parse(url);
    }
    return Release(
      version: (json['tag_name'] as String).replaceFirst('v', ''),
      page: Uri.parse(json['html_url'] as String),
      apk: apk,
    );
  }

  /// Installs [available]. Android asks the user first, and refuses a file that
  /// isn't signed with the same key as this app.
  Future<void> install() async {
    final release = _available;
    if (release == null || _progress != null) return;
    if (!isAndroid) {
      await _openPage(release.page);
      return;
    }

    _progress = 0;
    _error = null;
    _notify();
    try {
      await _openInstaller((await _download(release.apk!)).path);
    } on Exception catch (e) {
      _error = e;
    }
    _progress = null;
    _notify();
  }

  Future<File> _download(Uri url) async {
    await _deleteDownloads();
    final directory = await (await _downloads()).create(recursive: true);
    final file = File('${directory.path}/burn-rate.apk');

    final response = await _http.send(http.Request('GET', url));
    if (response.statusCode != 200) {
      throw HttpException('The download answered ${response.statusCode}');
    }
    final size = response.contentLength;
    var received = 0;
    final sink = file.openWrite();
    try {
      await for (final chunk in response.stream) {
        sink.add(chunk);
        received += chunk.length;
        if (size == null) continue;
        // Not for every chunk: there are thousands.
        final progress = (received * 100 ~/ size) / 100;
        if (progress != _progress) {
          _progress = progress;
          _notify();
        }
      }
    } finally {
      await sink.close();
    }
    return file;
  }

  /// res/xml/update_paths.xml lets Android's installer read this folder.
  Future<Directory> _downloads() async =>
      Directory('${(await _cacheDirectory()).path}/updates');

  Future<void> _deleteDownloads() async {
    final directory = await _downloads();
    if (directory.existsSync()) await directory.delete(recursive: true);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _http.close();
    super.dispose();
  }
}

/// Compares versions such as 0.10.0 and 0.9.1.
bool isNewer(String version, {required String than}) {
  final a = _numbers(version);
  final b = _numbers(than);
  if (a == null || b == null) return false;
  for (var i = 0; i < 3; i++) {
    if (a[i] != b[i]) return a[i] > b[i];
  }
  return false;
}

List<int>? _numbers(String version) {
  final match = RegExp(r'^(\d+)\.(\d+)\.(\d+)$').firstMatch(version);
  return match == null
      ? null
      : [for (var i = 1; i <= 3; i++) int.parse(match[i]!)];
}
