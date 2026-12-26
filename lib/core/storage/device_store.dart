// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One text kept on this device, encrypted, with one writer at a time: the sales a till made offline, the timer of a member.
// What is kept is work nobody else has, so a writer that read an older state never writes over a newer one, and what cannot
// be read is not dropped without a decision.
import 'dart:async';

import 'package:meta/meta.dart' show visibleForTesting;

import '../backend/auth_secret_store.dart';
import '../browser/cross_tab_lock.dart';

/// Where the device keeps one state: the app's encrypted store; a test and the Demo keep it in memory.
abstract interface class DeviceStore {
  /// What is kept; null for nothing.
  Future<String?> read();

  /// Keeps [json] in place of what is there.
  Future<void> write(String json);

  /// Writes [json] only when the store still holds [expected] (null: nothing), in one step; false when another writer of the
  /// same store (a second app instance) changed it since.
  Future<bool> writeIf(String? expected, String json);

  /// Keeps [raw] aside, beside the state and never over an earlier copy, with [note] (the decision taken on it). It throws
  /// when it cannot (no room): nothing is then dropped.
  Future<void> keepAside(String raw, String note);

  /// Takes the state out.
  Future<void> wipe();
}

/// A state kept for as long as the app is open.
class MemoryDeviceStore implements DeviceStore {
  MemoryDeviceStore([this._text]);

  String? _text;

  @override
  Future<String?> read() async => _text;

  @override
  Future<void> write(String json) async => _text = json;

  @override
  Future<bool> writeIf(String? expected, String json) async {
    if (_text != expected) return false;
    _text = json;
    return true;
  }

  /// Nothing outlives the app here, a copy no more than the state.
  @override
  Future<void> keepAside(String raw, String note) async {}

  @override
  Future<void> wipe() async => _text = null;
}

/// A state kept in the app's secure store (the platform key store; on the web it protects data at rest only), under the
/// name [entry].
///
/// Every read and write of a [group] of entries goes one at a time in this app, so a compare-and-write ([writeIf]) is one
/// step. On the web each step also holds the browser's lock of that group, so a second tab of the app never lands between
/// one tab's read and its write.
class SecureDeviceStore implements DeviceStore {
  SecureDeviceStore(
    this._secrets, {
    required this.entry,
    required this.group,
    this.before = const [],
    this.lock = underCrossTabLock,
    @visibleForTesting Map<String, Future<void>>? turns,
  }) : _turns = turns ?? _appTurns;

  final AuthSecretStore _secrets;

  /// The name the state is kept under. It names whose it is: the server, the business and what of theirs.
  final String entry;

  /// The entries that take turns with this one: those that share a name in [before].
  final String group;

  /// The names an earlier version kept the state under. A state found there belongs to the first entry that reads it: the
  /// read moves it, so a second one never finds the same again.
  final List<String> before;

  /// Holds each step for every open copy of the app (a browser tab).
  final CrossTabLock lock;

  // the steps of this app, one at a time per group; a test gives a second app its own
  final Map<String, Future<void>> _turns;
  static final Map<String, Future<void>> _appTurns = {};

  /// Runs [act] once every step of the group before it is over.
  Future<T> _inTurn<T>(Future<T> Function() act) {
    final before = _turns[group] ?? Future<void>.value();
    final done = Completer<void>();
    _turns[group] = done.future;
    return before.then((_) => lock(group, act)).whenComplete(done.complete);
  }

  /// What is kept, moved to its own name when an earlier version kept it under another.
  Future<String?> _held() async {
    final own = await _secrets.read(entry);
    if (own != null) return own;
    for (final key in before) {
      final kept = await _secrets.read(key);
      if (kept == null) continue;
      await _put(kept);
      return kept;
    }
    return null;
  }

  /// Keeps [json] under its own name only.
  Future<void> _put(String json) async {
    await _secrets.write(entry, json);
    for (final key in before) {
      await _secrets.delete(key);
    }
  }

  @override
  Future<String?> read() => _inTurn(_held);

  @override
  Future<void> write(String json) => _inTurn(() => _put(json));

  @override
  Future<bool> writeIf(String? expected, String json) => _inTurn(() async {
    if (await _held() != expected) return false;
    await _put(json);
    return true;
  });

  /// The copy and its note go under the first free number: an earlier copy is never written over.
  @override
  Future<void> keepAside(String raw, String note) => _inTurn(() async {
    var n = 1;
    while (await _secrets.read('$entry.aside.$n') != null) {
      n++;
    }
    await _secrets.write('$entry.aside.$n.note', note);
    await _secrets.write('$entry.aside.$n', raw);
  });

  @override
  Future<void> wipe() => _inTurn(() async {
    await _secrets.delete(entry);
    for (final key in before) {
      await _secrets.delete(key);
    }
  });
}
