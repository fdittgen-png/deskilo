// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4938 point 1 -- the till's offline state is kept per business AND till: two tills of a business (two sites) never
// share a queue, and a state kept under the business alone before is read once and moved, its unsent sales kept.
import 'package:deskilo/core/backend/auth_secret_store.dart';
import 'package:deskilo/features/money/data/secure_offline_store.dart';
import 'package:flutter_test/flutter_test.dart';

class _Memory implements AuthSecretStore {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  test('two tills of one business keep their own queue', () async {
    final secrets = _Memory();
    final front = SecureOfflineStore(
      secrets,
      workspaceId: 'ws-1',
      tillId: 'till-front',
    );
    final market = SecureOfflineStore(
      secrets,
      workspaceId: 'ws-1',
      tillId: 'till-market',
    );
    await front.write('{"sales":1}');
    expect(await market.read(), isNull);
    await market.write('{"sales":2}');
    expect(await front.read(), '{"sales":1}');
  });

  test('a queue kept under the business alone is read, then moved to the till on the next write', () async {
    final secrets = _Memory()..values['till.offline.ws-1'] = '{"sales":3}';
    final till = SecureOfflineStore(
      secrets,
      workspaceId: 'ws-1',
      tillId: 'till-front',
    );
    expect(
      await till.read(),
      '{"sales":3}',
      reason: 'unsent sales are not lost',
    );
    await till.write('{"sales":3,"sent":true}');
    expect(secrets.values.containsKey('till.offline.ws-1'), isFalse);
    expect(await till.read(), '{"sales":3,"sent":true}');
  });
}
