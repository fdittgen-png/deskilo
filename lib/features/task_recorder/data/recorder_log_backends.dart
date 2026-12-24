// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — the two real places a recording log lives: a file per
// recording under the app-support directory (every platform with a
// disk), and shared_preferences in a browser, whose page has no folder.
// Both bound what they hold; neither sends anything anywhere.

import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'recorder_log.dart';

/// A file per recording under `<app support>/task_recordings`.
class FileRecorderLogBackend implements RecorderLogBackend {
  /// [directory] pins the folder (tests); production resolves it lazily.
  FileRecorderLogBackend({Directory? directory}) : _dir = directory;

  Directory? _dir;

  Future<Directory> _folder() async {
    final existing = _dir;
    if (existing != null) return existing;
    final support = await getApplicationSupportDirectory();
    final dir = Directory('${support.path}/task_recordings');
    if (!dir.existsSync()) dir.createSync(recursive: true);
    return _dir = dir;
  }

  Future<File> _file(String key) async {
    if (!recorderKeyPattern.hasMatch(key)) {
      // Keys are digests; nothing else may become a path.
      throw ArgumentError.value(key, 'key', 'not a recording key');
    }
    return File('${(await _folder()).path}/$key.jsonl');
  }

  @override
  Future<void> append(String key, String text) async {
    final file = await _file(key);
    await file.writeAsString(text, mode: FileMode.append, flush: true);
  }

  @override
  Future<void> replace(String key, String text) async {
    final file = await _file(key);
    final staging = await file.parent.createTemp('.guide-');
    try {
      final staged = File('${staging.path}/value');
      await staged.writeAsString(text, flush: true);
      // Same-filesystem rename: readers see the old or new complete value.
      await staged.rename(file.path);
    } finally {
      await staging.delete(recursive: true);
    }
  }

  @override
  Future<String?> read(String key) async {
    final file = await _file(key);
    if (!file.existsSync()) return null;
    return file.readAsString();
  }

  @override
  Future<List<String>> keys(String prefix) async {
    final dir = await _folder();
    return [
      for (final entity in dir.listSync())
        if (entity is File && entity.path.endsWith('.jsonl'))
          if (entity.uri.pathSegments.last case final name
              when name.startsWith(prefix))
            name.substring(0, name.length - '.jsonl'.length),
    ]..sort();
  }

  @override
  Future<void> delete(String key) async {
    final file = await _file(key);
    if (file.existsSync()) await file.delete();
  }
}

/// The browser's local storage. Only what the page itself can keep: it is
/// lost with the site data, and it is never sent.
///
/// A log is its first line under the key of the recording and every further
/// append under a key of its own, `<recording>/<number>`, so a long
/// recording costs no more for its next step than a short one. A log written
/// before that is one value under the recording's key: it reads the same and
/// goes on with numbered steps.
///
/// Another tab writes to the same storage, and this one keeps a copy of it in
/// memory: whatever deletes reads the stored values anew first.
class PrefsRecorderLogBackend implements RecorderLogBackend, RecorderLogLeftovers {
  PrefsRecorderLogBackend({Future<SharedPreferences>? prefs})
    : _prefs = prefs ?? SharedPreferences.getInstance();

  final Future<SharedPreferences> _prefs;

  /// The number of the last further append of each log written since the page
  /// was opened, so the storage is not searched for every step.
  final Map<String, int> _last = {};

  static const _prefix = 'task_recorder.';

  /// The storage key of the further append [number] of [key].
  static String _partKey(String key, int number) => '$_prefix$key/$number';

  /// The numbers under which further appends of [key] are kept, in order.
  static List<int> _parts(SharedPreferences prefs, String key) {
    final start = '$_prefix$key/';
    return [
      for (final k in prefs.getKeys())
        if (k.startsWith(start)) ?int.tryParse(k.substring(start.length)),
    ]..sort();
  }

  /// Writes one value, or throws. setString changes its memory cache before
  /// persistence completes, so after a failure the cache is read again.
  static Future<void> _set(
    SharedPreferences prefs,
    String key,
    String text,
  ) async {
    try {
      if (!await prefs.setString(key, text)) {
        throw const FileSystemException('local storage refused a write');
      }
    } on Object {
      await prefs.reload();
      rethrow;
    }
  }

  @override
  Future<void> append(String key, String text) async {
    final prefs = await _prefs;
    if (!prefs.containsKey('$_prefix$key')) {
      return _set(prefs, '$_prefix$key', text);
    }
    final next = (_last[key] ?? _parts(prefs, key).lastOrNull ?? 0) + 1;
    await _set(prefs, _partKey(key, next), text);
    _last[key] = next;
  }

  @override
  Future<void> replace(String key, String text) async {
    final prefs = await _prefs;
    await prefs.reload();
    await _set(prefs, '$_prefix$key', text);
    await _removeParts(prefs, key);
  }

  /// The log up to the first missing step: what stands after a gap would
  /// otherwise read as if it had followed.
  @override
  Future<String?> read(String key) async {
    final prefs = await _prefs;
    final first = prefs.getString('$_prefix$key');
    if (first == null) return null;
    final log = StringBuffer(first);
    for (var i = 1; ; i++) {
      final part = prefs.getString(_partKey(key, i));
      if (part == null) return log.toString();
      log.write(part);
    }
  }

  @override
  Future<List<String>> keys(String prefix) async => [
    for (final k in (await _prefs).getKeys())
      if (k.startsWith('$_prefix$prefix') && !k.contains('/'))
        k.substring(_prefix.length),
  ]..sort();

  /// Deletes the whole log. The first line goes last: a deletion that stops
  /// half way leaves a recording that is still listed.
  @override
  Future<void> delete(String key) async {
    final prefs = await _prefs;
    await prefs.reload();
    await _removeParts(prefs, key);
    await _remove(prefs, '$_prefix$key');
  }

  @override
  Future<bool> hasLeftovers() async => _leftovers(await _prefs).isNotEmpty;

  /// Deletes every further append whose log is gone: a tab that did not know
  /// of the deletion wrote it.
  @override
  Future<void> removeLeftovers() async {
    final prefs = await _prefs;
    await prefs.reload();
    for (final k in _leftovers(prefs)) {
      await _remove(prefs, k);
    }
  }

  /// The storage keys of further appends whose log is gone. The first line of a
  /// log is written before and deleted after all others, so none of a living
  /// recording is among them.
  static List<String> _leftovers(SharedPreferences prefs) {
    final kept = prefs.getKeys();
    return [
      for (final k in kept)
        if (k.lastIndexOf('/') case final slash
            when slash >= 0 &&
                k.startsWith(_prefix) &&
                int.tryParse(k.substring(slash + 1)) != null &&
                recorderKeyPattern.hasMatch(
                  k.substring(_prefix.length, slash),
                ) &&
                !kept.contains(k.substring(0, slash)))
          k,
    ];
  }

  /// Deletes the further appends of [key], the last one first.
  Future<void> _removeParts(SharedPreferences prefs, String key) async {
    for (final number in _parts(prefs, key).reversed) {
      await _remove(prefs, _partKey(key, number));
    }
    _last.remove(key);
  }

  /// Deletes one value, or throws: a person who deletes something is told
  /// when it is still there.
  static Future<void> _remove(SharedPreferences prefs, String key) async {
    if (!await prefs.remove(key)) {
      throw const FileSystemException('local storage refused a deletion');
    }
  }
}
