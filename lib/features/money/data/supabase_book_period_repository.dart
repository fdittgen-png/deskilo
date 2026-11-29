// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/renderer_declaration.dart';

/// The book periods, the export log and their RPCs (0504). Reading checks
/// the right on the server; every write derives actor and rights there.
class SupabaseBookPeriodRepository implements BookPeriodRepository {
  SupabaseBookPeriodRepository(
    this._client, {
    Future<String> Function()? appVersion,
  }) : _appVersion = appVersion ?? _unknownVersion;

  /// The one source of the app version (#3336); '' when it cannot be told.
  final Future<String> Function() _appVersion;

  static Future<String> _unknownVersion() async => '';

  final SupabaseClient _client;

  @override
  Future<BookPeriodsOverview> fetch(String workspaceId) async =>
      BookPeriodsOverview.fromJson(
        await _client.rpc<Object?>(
          'book_periods_v1',
          params: {'p_workspace_id': workspaceId},
        ),
      );

  @override
  Future<BookPeriod> close(String workspaceId, DateTime from, DateTime to) async =>
      BookPeriod.fromJson(
        await _client.rpc<Object?>(
          'close_book_period_v1',
          params: {
            'p_workspace_id': workspaceId,
            'p_from': isoDay(from),
            'p_to': isoDay(to),
          },
        ),
      );

  @override
  Future<BookPeriod> reopen(
    String workspaceId,
    String periodId,
    String reason,
  ) async => BookPeriod.fromJson(
    await _client.rpc<Object?>(
      'reopen_book_period_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_period_id': periodId,
        'p_reason': reason,
      },
    ),
  );

  @override
  Future<String?> recordExport(String workspaceId, BookExportRecord record) async {
    final logged = await _client.rpc<Object?>(
      'record_book_export_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_format_id': record.formatId,
        'p_from': isoDay(record.from),
        'p_to': isoDay(record.to),
        'p_sha256': record.sha256,
        'p_bytes': record.bytes,
        'p_rows': record.rows,
        'p_documents': record.documents,
        'p_profile_id': ?record.profileId,
        // #3336 — declared, never proof: the server keeps it apart
        'p_declared': RendererDeclaration(
          renderer: record.formatId,
          appVersion: await _appVersion(),
        ).toJson(),
      },
    );
    return logged is Map && logged['logged'] == true ? '${logged['id']}' : null;
  }

  @override
  Future<List<BookExport>> fetchExportLog(
    String workspaceId,
    DateTime from,
    DateTime to,
  ) async {
    // The log itself, under its read policy (viewFinances, exportData or
    // the owner): it names the member who made each file.
    final rows = await fetchAllPages(table: 'book_exports', build: () => _client.from('book_exports')
        .select(
          'id, format_id, period_from, period_to, sha256, byte_count, '
          'row_count, document_count, closed_period, exported_at, '
          'exported_by_member_id',
        )
        .eq('workspace_id', workspaceId)
        .lte('period_from', isoDay(to))
        .gte('period_to', isoDay(from))
        .order('exported_at', ascending: false)
        .order('id', ascending: true));
    return [for (final r in rows) BookExport.fromJson(r)];
  }
}
