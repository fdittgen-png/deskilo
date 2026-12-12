// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/backend/auth_secret_store.dart';
import '../domain/till_offline_queue.dart';

/// #4373 -- the offline state of one till, kept in the app's existing secure store (the platform key store; on the web it
/// protects data at rest only). It holds prices, a session number and cash sales -- never card data.
///
/// #4938 -- one entry per business AND till, so two tills of a business (two sites) never share a queue. A state kept
/// under the business alone, before, is read once and moved: its unsent sales are not lost.
class SecureOfflineStore implements OfflineStore {
  SecureOfflineStore(this._secrets, {required this.workspaceId, required this.tillId});

  final AuthSecretStore _secrets;
  final String workspaceId;
  final String tillId;

  String get _key => 'till.offline.$workspaceId.$tillId';
  String get _formerKey => 'till.offline.$workspaceId';

  @override
  Future<String?> read() async => await _secrets.read(_key) ?? await _secrets.read(_formerKey);

  @override
  Future<void> write(String json) async {
    await _secrets.write(_key, json);
    await _secrets.delete(_formerKey);
  }

  @override
  Future<void> wipe() async {
    await _secrets.delete(_key);
    await _secrets.delete(_formerKey);
  }
}
