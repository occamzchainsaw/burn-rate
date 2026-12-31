import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// Updates on Linux and Windows, where the app is a folder with its files.
///
/// Windows locks the files of a running program, so the app can't replace
/// itself. The new version does it: [startNewVersion] unpacks and starts it in
/// a temporary place, and there it runs [installTo] instead of the app.

/// Starts the app with [installTo]. The folder of the old version follows.
const installArgument = '--install-to';

/// Tells the old version that it couldn't be replaced.
const installFailedArgument = '--install-failed';

final _executable = Platform.isWindows ? 'burn_rate_app.exe' : 'burn_rate_app';

Directory get _appFolder => File(Platform.resolvedExecutable).parent;

/// Whether this user may change the folder that the app is in
bool canReplaceApp() {
  try {
    _appFolder.createTempSync('.update').deleteSync();
    return true;
  } on FileSystemException {
    return false;
  }
}

/// Unpacks [archive] from a release, starts what is in it and ends this app.
Future<void> startNewVersion(String archive) async {
  final folder = Directory('${File(archive).parent.path}/unpacked')
    ..createSync();
  // Windows has a tar too, which can read zip files. The one that comes with
  // Git can't, and may be found first.
  final tar = Platform.isWindows
      ? '${Platform.environment['SystemRoot']}\\System32\\tar.exe'
      : 'tar';
  final result = await Process.run(tar, ['-xf', archive, '-C', folder.path]);
  if (result.exitCode != 0) {
    throw FileSystemException('${result.stderr}', archive);
  }
  await Process.start('${folder.path}/burn-rate/$_executable', [
    installArgument,
    _appFolder.path,
  ], mode: ProcessStartMode.detached);
  exit(0);
}

/// Runs in the new version: puts it into [folder] and starts it from there.
Future<void> installTo(Directory folder) async {
  var arguments = <String>[];
  try {
    await replaceFiles(from: _appFolder, to: folder);
  } on Exception {
    arguments = [installFailedArgument];
  }
  await Process.start(
    '${folder.path}/$_executable',
    arguments,
    workingDirectory: folder.path,
    mode: ProcessStartMode.detached,
  );
  exit(0);
}

/// Replaces the files and folders in [to] that are also in [from]. Others stay,
/// because they aren't from the app. If it throws, nothing has changed.
Future<void> replaceFiles({
  required Directory from,
  required Directory to,
  Duration patience = const Duration(seconds: 30),
  @visibleForTesting void Function(String from, String to) move = _move,
}) async {
  final names = [for (final entity in from.listSync()) _name(entity)];
  final work = Directory('${to.path}/.update');
  if (work.existsSync()) work.deleteSync(recursive: true);
  final next = Directory('${work.path}/new')..createSync(recursive: true);
  final previous = Directory('${work.path}/old')..createSync();
  try {
    // Copying takes long and can fail, so it comes before touching anything.
    _copy(from, next);
    final giveUp = DateTime.now().add(patience);
    while (true) {
      try {
        _swap(names, to: to, next: next, previous: previous, move: move);
        break;
      } on FileSystemException {
        // The old version is still closing.
        if (DateTime.now().isAfter(giveUp)) rethrow;
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }
    }
  } finally {
    try {
      work.deleteSync(recursive: true);
    } on FileSystemException {
      // The next update does it.
    }
  }
}

void _swap(
  List<String> names, {
  required Directory to,
  required Directory next,
  required Directory previous,
  required void Function(String from, String to) move,
}) {
  final moved = <(String, String)>[];
  void moveAndNote(String from, String to) {
    move(from, to);
    moved.add((from, to));
  }

  try {
    for (final name in names) {
      final current = '${to.path}/$name';
      if (FileSystemEntity.typeSync(current) != FileSystemEntityType.notFound) {
        moveAndNote(current, '${previous.path}/$name');
      }
      moveAndNote('${next.path}/$name', current);
    }
  } on FileSystemException {
    for (final (from, to) in moved.reversed) {
      move(to, from);
    }
    rethrow;
  }
}

void _move(String from, String to) => FileSystemEntity.isDirectorySync(from)
    ? Directory(from).renameSync(to)
    : File(from).renameSync(to);

void _copy(Directory from, Directory to) {
  for (final entity in from.listSync()) {
    final path = '${to.path}/${_name(entity)}';
    switch (entity) {
      case Directory():
        _copy(entity, Directory(path)..createSync());
      case File():
        entity.copySync(path);
    }
  }
}

String _name(FileSystemEntity entity) =>
    entity.path.substring(entity.parent.path.length + 1);
