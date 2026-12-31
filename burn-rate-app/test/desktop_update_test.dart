import 'dart:io';

import 'package:burn_rate_app/src/desktop_update.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late Directory from;
  late Directory to;

  void write(Directory directory, Map<String, String> files) {
    for (final MapEntry(key: name, value: text) in files.entries) {
      File('${directory.path}/$name')
        ..createSync(recursive: true)
        ..writeAsStringSync(text);
    }
  }

  Map<String, String> read(Directory directory) => {
    for (final file in directory.listSync(recursive: true).whereType<File>())
      file.path.substring(directory.path.length + 1).replaceAll(r'\', '/'): file
          .readAsStringSync(),
  };

  const old = {
    'burn_rate_app': 'old',
    'data/app.so': 'old',
    'data/removed': 'old',
    'notes.txt': 'not from the app',
  };
  const updated = {
    'burn_rate_app': 'new',
    'data/app.so': 'new',
    'lib/added.so': 'new',
  };

  setUp(() {
    root = Directory.systemTemp.createTempSync('burn_rate_desktop_test_');
    from = Directory('${root.path}/from');
    to = Directory('${root.path}/to');
    write(from, updated);
    write(to, old);
  });

  tearDown(() => root.deleteSync(recursive: true));

  void rename(String from, String to) => FileSystemEntity.isDirectorySync(from)
      ? Directory(from).renameSync(to)
      : File(from).renameSync(to);

  test('replaces the app and leaves other files alone', () async {
    // Left from an update that was interrupted
    write(to, {'.update/new/data/app.so': 'half'});
    await replaceFiles(from: from, to: to);
    expect(read(to), {...updated, 'notes.txt': 'not from the app'});
    expect(read(from), updated);
    expect(Directory('${to.path}/.update').existsSync(), isFalse);
  });

  test('keeps the app executable', () async {
    Process.runSync('chmod', ['755', '${from.path}/burn_rate_app']);
    await replaceFiles(from: from, to: to);
    final mode = File('${to.path}/burn_rate_app').statSync().modeString();
    expect(mode, 'rwxr-xr-x');
  }, skip: Platform.isWindows);

  test('waits while the old version is running', () async {
    var attempts = 0;
    await replaceFiles(
      from: from,
      to: to,
      move: (from, to) {
        if (from.endsWith('to/data') && ++attempts < 3) {
          throw FileSystemException('in use', from);
        }
        rename(from, to);
      },
    );
    expect(attempts, 3);
    expect(read(to), {...updated, 'notes.txt': 'not from the app'});
  });

  for (final name in ['burn_rate_app', 'data', 'lib']) {
    test('changes nothing if $name stays locked', () async {
      await expectLater(
        replaceFiles(
          from: from,
          to: to,
          patience: Duration.zero,
          move: (from, to) {
            if (from.endsWith('new/$name')) {
              throw FileSystemException('in use', from);
            }
            rename(from, to);
          },
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(read(to), old);
    });
  }
}
