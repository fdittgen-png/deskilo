// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- before anything is written to a board, its whole flash is read back and kept in a file on this device: what
// the board held can be written back by hand if the write goes wrong. A backup that cannot be kept stops the write
// before it begins. It holds the board's settings and identity (its sign-in, its Wi-Fi passwords), so it is kept
// encrypted (AES-256-GCM, with a key kept in this computer's secure storage), in a file only this user can read, and
// deleted once the board has shown that it works, when the board is forgotten, or after the retention this device keeps
// (board_ready_waits.dart). A backup whose key is missing or another is unreadable: refused, never read as it lies.
// Neither its bytes nor its place on disk are traced.
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart' show getApplicationSupportDirectory;
import 'package:pointycastle/export.dart';

import '../../backend/auth_secret_store.dart';
import '../../failure/app_failure.dart' show TypedRefusal;
import '../../trace/trace_logger.dart';

/// A backup that cannot be read: its key is missing or another, or it is not one this app wrote.
class BoardBackupUnreadable implements TypedRefusal {
  const BoardBackupUnreadable();

  @override
  String toString() => 'BoardBackupUnreadable';
}

/// Where backups are kept.
abstract interface class BoardBackupStore {
  /// Keeps [bytes] as [name]; where it is kept.
  Future<String> keep(String name, Uint8List bytes);

  /// Whether the backup kept at [where] is still there and can be read.
  Future<bool> has(String where);

  /// The backup kept at [where]. Throws [BoardBackupUnreadable].
  Future<Uint8List> read(String where);

  /// Deletes the backup kept at [where]; nothing when it is gone already.
  Future<void> remove(String where);

  /// Deletes every backup kept longer than [retention] at [now].
  Future<void> expire(Duration retention, DateTime now);
}


/// The backups in the app's own folder on this computer (per user), under board-backups, encrypted with the key kept in
/// [secrets].
class FileBoardBackups implements BoardBackupStore {
  FileBoardBackups({this.secrets = const PlatformAuthSecretStore(), Future<Directory> Function()? root})
    : _root = root ?? getApplicationSupportDirectory;

  /// Where the key is kept.
  final AuthSecretStore secrets;
  final Future<Directory> Function() _root;

  static const _folder = 'board-backups';
  static const _keyName = 'deskilo.board_backup_key';
  static const _magic = [0x44, 0x4b, 0x42, 0x31]; // DKB1
  static const _nonceBytes = 12, _keyBytes = 32, _tagBits = 128;

  Future<Directory> _dir() async {
    final dir = Directory('${(await _root()).path}${Platform.pathSeparator}$_folder');
    await dir.create(recursive: true);
    await _ownerOnly(dir.path, '700');
    return dir;
  }

  Future<Uint8List?> _key({required bool create}) async {
    final kept = await secrets.read(_keyName);
    if (kept != null) {
      try {
        final key = base64Decode(kept);
        if (key.length == _keyBytes) return key;
      } on FormatException catch (e, st) {
        // a key of another shape reads as none: the backup is refused
        TraceLogger.instance.warn('devices', 'the board backup key is of another shape', error: e, stackTrace: st);
      }
      return null;
    }
    if (!create) return null;
    final key = _random(_keyBytes);
    await secrets.write(_keyName, base64Encode(key));
    return key;
  }

  static Uint8List _random(int n) {
    final r = Random.secure();
    return Uint8List.fromList([for (var i = 0; i < n; i++) r.nextInt(256)]);
  }

  static GCMBlockCipher _cipher(bool encrypt, Uint8List key, Uint8List nonce, String name) =>
      GCMBlockCipher(AESEngine())..init(encrypt, AEADParameters(KeyParameter(key), _tagBits, nonce, utf8.encode(name)));

  @override
  Future<String> keep(String name, Uint8List bytes) async {
    final key = (await _key(create: true))!;
    final nonce = _random(_nonceBytes);
    final sealed = _cipher(true, key, nonce, name).process(bytes);
    final file = File('${(await _dir()).path}${Platform.pathSeparator}$name');
    // the file is made only this user's before a byte goes in
    await file.writeAsBytes(const [], flush: true);
    await _ownerOnly(file.path, '600');
    await file.writeAsBytes([..._magic, ...nonce, ...sealed], flush: true);
    return file.path;
  }

  @override
  Future<bool> has(String where) async {
    try {
      await read(where);
      return true;
    } on BoardBackupUnreadable catch (e, st) {
      // a backup that cannot be read is taken again, never used
      TraceLogger.instance.warn('devices', 'a board backup cannot be read', error: e, stackTrace: st);
      return false;
    }
  }

  @override
  Future<Uint8List> read(String where) async {
    final file = File(where);
    final key = await _key(create: false);
    if (key == null || !file.existsSync()) throw const BoardBackupUnreadable();
    final raw = await file.readAsBytes();
    if (raw.length < _magic.length + _nonceBytes + _tagBits ~/ 8 ||
        !Iterable<int>.generate(_magic.length).every((i) => raw[i] == _magic[i])) {
      throw const BoardBackupUnreadable();
    }
    final nonce = raw.sublist(_magic.length, _magic.length + _nonceBytes);
    final name = where.split(Platform.pathSeparator).last;
    try {
      return _cipher(false, key, nonce, name).process(raw.sublist(_magic.length + _nonceBytes));
    } on InvalidCipherTextException catch (e, st) {
      // another key, or a file changed: refused
      Error.throwWithStackTrace(const BoardBackupUnreadable(), st);
    }
  }

  @override
  Future<void> remove(String where) async {
    final file = File(where);
    if (file.existsSync()) await file.delete();
  }

  @override
  Future<void> expire(Duration retention, DateTime now) async {
    final dir = await _dir();
    for (final entry in dir.listSync().whereType<File>()) {
      if (now.difference(entry.statSync().modified) > retention) await entry.delete();
    }
  }

  /// Only this user may read [path] (macOS and Linux); Windows keeps the app's folder per user already.
  static Future<void> _ownerOnly(String path, String mode) async {
    if (Platform.isWindows) return;
    final done = await Process.run('chmod', [mode, path]);
    if (done.exitCode != 0) throw FileSystemException('the backup could not be made private', path);
  }
}
