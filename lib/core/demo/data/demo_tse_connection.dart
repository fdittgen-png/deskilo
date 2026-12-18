// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Demo's TSE connection: kept in memory as the server keeps it, the secrets' names only.
import 'package:deskilo/features/money/domain/tse_connection.dart';

import 'demo_dsfinvk.dart';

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

/// #4370 -- the Demo's tax export: the shop's week for any period asked, its exports recorded in memory.
class DemoDsfinvk implements DsfinvkPort {
  final List<String> _recorded = [];

  @override
  Future<DsfinvkPeriod> period(String workspaceId, {required DateTime from, required DateTime to}) async =>
      DsfinvkPeriod.fromJson(demoDsfinvkWeek());

  @override
  Future<DsfinvkRecorded> record(String workspaceId, DsfinvkExportFacts export) async {
    final repeated = _recorded.contains(export.sha256);
    _recorded.add(export.sha256);
    return (repeated: repeated);
  }

  @override
  Future<TseRegistration> registration(String workspaceId) async => TseRegistration.fromJson(demoTseRegistration());
}
