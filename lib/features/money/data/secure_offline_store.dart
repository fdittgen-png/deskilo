// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import '../../../core/backend/auth_secret_store.dart';
import '../domain/till_offline_queue.dart';

/// #4373 -- the offline state of one till, kept in the app's existing secure store (the platform key store; on the web it
/// protects data at rest only). It holds prices, a session number and cash sales -- never card data.
///
/// #4960 -- one entry per installation and business: two installations whose businesses share an id never read each other's
/// sales. A store kept before (one entry per business) is read until the first write, which moves it here. Every read and
/// write of one entry goes one at a time in this app, so a compare-and-write ([writeIf]) is one step for every queue of the app.
class SecureOfflineStore implements OfflineStore {
  SecureOfflineStore(this._secrets, {required this.workspaceId, required this.installation});

  final AuthSecretStore _secrets;
  final String workspaceId;

  /// The installation's host: what the entry is kept under beside the business.
  final String installation;

  String get _key => 'till.offline.$installation.$workspaceId';
  String get _before => 'till.offline.$workspaceId';

  static final Map<String, Future<void>> _turns = {};

  Future<T> _inTurn<T>(Future<T> Function() act) {
    final before = _turns[_key] ?? Future<void>.value();
    final done = Completer<void>();
    _turns[_key] = done.future;
    return before.then((_) => act()).whenComplete(done.complete);
  }

  Future<String?> _held() async => await _secrets.read(_key) ?? await _secrets.read(_before);

  Future<void> _put(String json) async {
    await _secrets.write(_key, json);
    await _secrets.delete(_before);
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
    await _secrets.delete(_before);
  });
}
