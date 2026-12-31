import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:burn_rate_app/src/updater.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// Answers like GitHub does for the latest release.
class FakeGitHub {
  FakeGitHub({required this.version});

  static const file = 'the new app';

  /// Null if there is no release
  String? version;
  bool hasFiles = true;
  int downloadStatus = 200;

  final requests = <Uri>[];

  /// Names and contents of the files that were installed
  final installed = <(String, String)>[];
  final openedPages = <Uri>[];

  /// Whether a computer lets the app change its own folder
  bool canReplaceApp = true;

  Updater updater({
    required String current,
    Directory? cache,
    bool hasFailed = false,
  }) => Updater(
    current: current,
    hasFailed: hasFailed,
    canReplaceApp: () => canReplaceApp,
    cacheDirectory: () async =>
        cache ??= Directory.systemTemp.createTempSync('burn_rate_update_test_'),
    startInstaller: (path) async => installed.add((
      path.substring(File(path).parent.path.length + 1),
      File(path).readAsStringSync(),
    )),
    openPage: (page) async {
      openedPages.add(page);
      return true;
    },
    httpClient: MockClient((request) async {
      requests.add(request.url);
      if (request.url.path.startsWith('/files/')) {
        return http.Response(file, downloadStatus);
      }
      if (version == null) return http.Response('{}', 404);
      return http.Response(
        jsonEncode({
          'tag_name': 'v$version',
          'html_url': 'https://github.test/releases/v$version',
          'assets': [
            if (hasFiles)
              for (final name in [
                'BurnRate-linux-x64.tar.gz',
                'BurnRate-windows-x64.zip',
                'BurnRate.apk',
              ])
                {
                  'name': name,
                  'browser_download_url': 'https://github.test/files/$name',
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
