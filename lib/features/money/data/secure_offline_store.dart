// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:meta/meta.dart' show visibleForTesting;

import '../../../core/backend/auth_secret_store.dart';
import '../../../core/browser/cross_tab_lock.dart';
import '../domain/till_offline_queue.dart';

/// #4373 -- the offline state of one till, kept in the app's existing secure store (the platform key store; on the web it
/// protects data at rest only). It holds prices, a session number and cash sales -- never card data.
///
/// #4960 -- one entry per installation and business: two installations whose businesses share an id never read each other's
/// sales. #4938 -- and per till, so two tills of one business (two sites) never share a queue.
///
/// A state kept before (per installation and business, or per business alone) belongs to the first till that reads it: the
/// read moves it to that till's entry, so a second till never sends the same sales again. Every read and write of a
/// business's entries goes one at a time in this app, so a compare-and-write ([writeIf]) and that move are one step each.
/// On the web each step also holds the browser's lock of the business's entries, so a second tab of the app never lands
/// between one tab's read and its write.
class SecureOfflineStore implements OfflineStore {
  SecureOfflineStore(
    this._secrets, {
    required this.workspaceId,
    required this.installation,
    required this.tillId,
    this.lock = underCrossTabLock,
    @visibleForTesting Map<String, Future<void>>? turns,
  }) : _turns = turns ?? _appTurns;

  final AuthSecretStore _secrets;
  final String workspaceId;

  /// The installation's host: what the entry is kept under beside the business.
  final String installation;

  /// The till whose state this is.
  final String tillId;

  String get _business => 'till.offline.$installation.$workspaceId';
  String get _key => '$_business.$tillId';
  List<String> get _before => [_business, 'till.offline.$workspaceId'];

  /// #4960 -- holds each step for every open copy of the app (a browser tab).
  final CrossTabLock lock;

  // the steps of this app, one at a time per business; a test gives a second app its own
  final Map<String, Future<void>> _turns;
  static final Map<String, Future<void>> _appTurns = {};

  Future<T> _inTurn<T>(Future<T> Function() act) {
    final before = _turns[_business] ?? Future<void>.value();
    final done = Completer<void>();
    _turns[_business] = done.future;
    return before.then((_) => lock(_business, act)).whenComplete(done.complete);
  }

  Future<String?> _held() async {
    final own = await _secrets.read(_key);
    if (own != null) return own;
    for (final key in _before) {
      final kept = await _secrets.read(key);
      if (kept == null) continue;
      await _put(kept);
      return kept;
    }
    return null;
  }

  Future<void> _put(String json) async {
    await _secrets.write(_key, json);
    for (final key in _before) {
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

  /// #4962 -- the copy and its note go under the first free number: an earlier copy is never written over.
  @override
  Future<void> keepAside(String raw, String note) => _inTurn(() async {
    var n = 1;
    while (await _secrets.read('$_key.aside.$n') != null) {
      n++;
    }
    await _secrets.write('$_key.aside.$n.note', note);
    await _secrets.write('$_key.aside.$n', raw);
  });

  @override
  Future<void> wipe() => _inTurn(() async {
    await _secrets.delete(_key);
    for (final key in _before) {
      await _secrets.delete(key);
    }
  });
}
