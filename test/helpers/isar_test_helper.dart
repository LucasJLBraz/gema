import 'dart:ffi';
import 'dart:io';

import 'package:isar/isar.dart';

import 'package:gema/core/db/database.dart' as db;

String _isarLibraryFileName() {
  if (Platform.isMacOS) return 'libisar.dylib';
  if (Platform.isWindows) return 'isar.dll';
  return 'libisar.so';
}

/// Initializes Isar Core safely across parallel `flutter test` isolates.
///
/// Uses an inter-process exclusive file lock when downloading the native
/// library so concurrent isolates never truncate `libisar.so` while another
/// isolate has it memory-mapped (preventing SIGBUS / -7 on CI).
Future<void> ensureIsarCoreInitialized() async {
  final libName = _isarLibraryFileName();
  final libPath = '${Directory.current.path}${Platform.pathSeparator}$libName';
  final libFile = File(libPath);

  if (libFile.existsSync() && libFile.lengthSync() > 0) {
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): libPath},
      download: false,
    );
    return;
  }

  final lockFile = File(
    '${Directory.systemTemp.path}${Platform.pathSeparator}gema_$libName.lock',
  );
  final raf = await lockFile.open(mode: FileMode.write);
  try {
    await raf.lock(FileLock.blockingExclusive);
    final alreadyReady = libFile.existsSync() && libFile.lengthSync() > 0;
    await Isar.initializeIsarCore(
      libraries: {Abi.current(): libPath},
      download: !alreadyReady,
    );
  } finally {
    await raf.unlock();
    await raf.close();
  }
}

/// Opens a fresh temporary Isar instance, assigns it to `db.isar`, and returns
/// the temporary directory so callers can close & delete it in `tearDown`.
Future<Directory> openTestIsar({
  List<CollectionSchema<dynamic>> schemas = db.gemaSchemas,
  String prefix = 'gema_isar_test_',
}) async {
  final tempDir = await Directory.systemTemp.createTemp(prefix);
  db.isar = await Isar.open(schemas, directory: tempDir.path);
  return tempDir;
}

Future<void> closeTestIsar(Directory tempDir) async {
  if (db.isar.isOpen) {
    await db.isar.close(deleteFromDisk: true);
  }
  if (await tempDir.exists()) {
    await tempDir.delete(recursive: true);
  }
}
