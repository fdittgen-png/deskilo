// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Demo's TSE connection: kept in memory as the server keeps it, the secrets' names only.
import 'package:deskilo/features/money/domain/tse_connection.dart';

class DemoTseConnection implements TseConnectionPort {
  TseStatus _status = const TseStatus(connected: false);

  @override
  Future<TseStatus> status(String workspaceId) async => _status;

  @override
  Future<TseStatus> connect(
    String workspaceId, {
    required String tssId,
    required TseEnvironment environment,
    required Map<String, String> secrets,
  }) async {
    final set = {
      ..._status.secretsSet,
      for (final e in secrets.entries)
        if (e.value.trim().isNotEmpty) e.key,
    }.toList()..sort();
    return _status = TseStatus(
      connected: true,
      tssId: tssId,
      environment: environment,
      secretsSet: set,
      clients: _status.clients,
    );
  }

  @override
  Future<TseStatus> disconnect(String workspaceId) async =>
      _status = const TseStatus(connected: false);
}
