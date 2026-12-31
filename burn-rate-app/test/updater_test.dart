import 'dart:io';

import 'package:burn_rate_app/src/describe_error.dart';
import 'package:burn_rate_app/src/updater.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_github.dart';

void main() {
  late Directory cache;
  late FakeGitHub github;
  late Updater updater;

  setUp(() {
    cache = Directory.systemTemp.createTempSync('burn_rate_update_test_');
    github = FakeGitHub(version: '0.4.0');
    updater = github.updater(current: '0.3.0', cache: cache);
  });

  tearDown(() {
    updater.dispose();
    cache.deleteSync(recursive: true);
  });

  test('compares versions by number', () {
    expect(isNewer('0.10.0', than: '0.9.1'), isTrue);
    expect(isNewer('1.0.0', than: '0.9.9'), isTrue);
    expect(isNewer('0.3.0', than: '0.3.0'), isFalse);
    expect(isNewer('0.2.9', than: '0.3.0'), isFalse);
    expect(isNewer('nightly', than: '0.3.0'), isFalse);
  });

  test('downloads and installs a newer version', () async {
    await updater.check();
    expect(updater.available?.version, '0.4.0');

    await updater.install();
    expect(updater.error, isNull);
    expect(updater.progress, isNull);
    expect(github.installed, [('BurnRate.apk', FakeGitHub.file)]);
  });

  test('removes the download once it is installed', () async {
    await updater.check();
    await updater.install();
    expect(cache.listSync(), isNotEmpty);

    final updated = github.updater(current: '0.4.0', cache: cache);
    addTearDown(updated.dispose);
    await updated.check();
    expect(updated.available, isNull);
    expect(updated.checkedAt, isNotNull);
    expect(cache.listSync(), isEmpty);
  });

  test('a failed download can be tried again', () async {
    await updater.check();
    github.downloadStatus = 503;
    await updater.install();
    expect(updater.error, isNotNull);
    expect(github.installed, isEmpty);

    github.downloadStatus = 200;
    await updater.install();
    expect(updater.error, isNull);
    expect(github.installed, hasLength(1));
  });

  test('works while there is no release', () async {
    github.version = null;
    await updater.check();
    expect(updater.available, isNull);
    expect(updater.error, isNull);
  });

  test('waits until the release has its files', () async {
    github.hasFiles = false;
    await updater.check();
    expect(updater.available, isNull);

    github.hasFiles = true;
    await updater.check();
    expect(updater.available?.version, '0.4.0');
  });

  test('asks GitHub only a few times a day by itself', () async {
    await updater.checkIfDue();
    await updater.checkIfDue();
    expect(github.requests, hasLength(1));
    await updater.check();
    expect(github.requests, hasLength(2));
  });

  group('on a computer', () {
    void useComputer(TargetPlatform platform) {
      debugDefaultTargetPlatformOverride = platform;
      addTearDown(() => debugDefaultTargetPlatformOverride = null);
    }

    for (final (platform, name) in [
      (TargetPlatform.linux, 'BurnRate-linux-x64.tar.gz'),
      (TargetPlatform.windows, 'BurnRate-windows-x64.zip'),
    ]) {
      test('installs $name', () async {
        useComputer(platform);
        await updater.check();
        expect(updater.canInstall, isTrue);
        await updater.install();
        expect(github.installed, [(name, FakeGitHub.file)]);
        expect(github.openedPages, isEmpty);
      });
    }

    final page = Uri.parse('https://github.test/releases/v0.4.0');

    test('opens the download page if its folder is read-only', () async {
      useComputer(TargetPlatform.linux);
      github.canReplaceApp = false;
      await updater.check();
      expect(updater.canInstall, isFalse);
      await updater.install();
      expect(github.openedPages, [page]);
      expect(github.installed, isEmpty);
    });

    test('opens the download page after a failed update', () async {
      useComputer(TargetPlatform.linux);
      final failed = github.updater(
        current: '0.3.0',
        cache: cache,
        hasFailed: true,
      );
      addTearDown(failed.dispose);
      await failed.check();
      expect(describeUpdate(failed), contains("couldn't be installed"));
      await failed.install();
      expect(github.openedPages, [page]);
    });
  });
}
