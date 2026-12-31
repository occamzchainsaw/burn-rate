import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burn_rate_app/src/updater.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Answers like GitHub does for the latest release.
class FakeGitHub {
  FakeGitHub({required this.version});

  static const apk = 'the new app';

  /// Null if there is no release
  String? version;
  bool hasApk = true;
  int downloadStatus = 200;

  final requests = <Uri>[];

  /// Contents of the files that were given to Android's installer
  final installed = <String>[];
  final openedPages = <Uri>[];

  Updater updater({required String current, Directory? cache}) => Updater(
    current: current,
    cacheDirectory: () async =>
        cache ??= Directory.systemTemp.createTempSync('burn_rate_update_test_'),
    openInstaller: (path) async => installed.add(File(path).readAsStringSync()),
    openPage: (page) async {
      openedPages.add(page);
      return true;
    },
    httpClient: MockClient((request) async {
      requests.add(request.url);
      if (request.url.path.endsWith('.apk')) {
        return http.Response(apk, downloadStatus);
      }
      if (version == null) return http.Response('{}', 404);
      return http.Response(
        jsonEncode({
          'tag_name': 'v$version',
          'html_url': 'https://github.test/releases/v$version',
          'assets': [
            {
              'name': 'BurnRate-windows.zip',
              'browser_download_url': 'https://github.test/BurnRate.zip',
            },
            if (hasApk)
              {
                'name': 'BurnRate.apk',
                'browser_download_url': 'https://github.test/BurnRate.apk',
              },
          ],
        }),
        200,
      );
    }),
  );
}

extension UpdaterWaiting on Updater {
  /// Completes when no download is running.
  Future<void> get finished async {
    while (progress != null) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }
}
