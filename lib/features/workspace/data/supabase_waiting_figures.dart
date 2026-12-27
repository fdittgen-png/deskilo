// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of What needs you from the server of a business, in one read. An installation takes its migrations when its
// operator does, so a server may not have that read yet: that is an answer, remembered until the app starts again.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/schema_version.dart' show isMissingFunction;
import '../../../core/trace/trace_logger.dart';
import '../domain/waiting_figures.dart';

/// The clients whose server was found to have no figures.
final _without = Expando<bool>('servers without waiting figures');

/// Reads `workspace_waiting_v1`.
class SupabaseWaitingFigures implements WaitingFigures {
  const SupabaseWaitingFigures(this._client);

  final SupabaseClient _client;

  @override
  bool get answers => _without[_client] != true;

  @override
  Future<WaitingAnswer?> read(String workspaceId, Set<String> sources) async {
    if (!answers) return null;
    try {
      final r = JsonReader.of(
        await _client.rpc<Object?>(
          'workspace_waiting_v1',
          params: {'p_workspace_id': workspaceId, 'p_only': [...sources]..sort()},
        ),
        context: 'waiting figures',
      );
      final failed = {...r.strings('failed')};
      final said = r.objectOrAbsent('figures');
      final figures = <String, WaitingFigure>{};
      for (final source in said.json.keys) {
        try {
          figures[source] = _figure(said.objectOrAbsent(source));
        } on JsonShapeException catch (e, st) {
          // one figure this version cannot read is that source not read, and the others stand
          TraceLogger.instance.warn('workspace', 'waiting figure of $source unreadable', error: e, stackTrace: st);
          failed.add(source);
        }
      }
      return (figures: figures, failed: failed);
    } on PostgrestException catch (e, st) {
      if (!isMissingFunction(e)) rethrow;
      _without[_client] = true;
      TraceLogger.instance.log(
        TraceLevel.info,
        'workspace',
        'the server has no waiting figures yet: each source reads its list',
        stackTrace: st,
      );
      return null;
    }
  }
}

/// One source's figure as the server words it.
WaitingFigure _figure(JsonReader r) {
  final waits = r.objectOrAbsent('waits');
  return WaitingFigure(
    count: r.integer('count'),
    since: r.dateTimeOrNull('since'),
    due: r.dateTimeOrNull('due'),
    waits: {for (final id in waits.json.keys) id: waits.dateTimeOrNull(id)},
    document: switch (r.objectOrNull('document')) {
      final d? => (
        id: d.string('id'),
        number: d.stringOr('number'),
        sender: d.stringOr('supplier_name'),
        grossMinor: d.integer('gross_cents'),
        currency: d.string('currency'),
        dueOn: d.stringOrNull('due_date'),
        type: d.stringOr('document_type', '380'),
      ),
      null => null,
    },
    days: [
      if (r.json.containsKey('days'))
        ...r.objects('days', (d) => (due: d.dateTime('due'), count: d.integer('count'), task: d.stringOrNull('task'))),
    ],
  );
}
