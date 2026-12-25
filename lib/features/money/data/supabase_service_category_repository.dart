// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 -- the service categories of a business, read from the table and kept through the two commands (1018).
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_error.dart' show serverErrorCode;
import '../../../core/trace/trace_logger.dart';
import '../domain/service_category.dart';
import 'service_activity_row.dart';

class SupabaseServiceCategoryRepository implements ServiceCategoryRepository {
  SupabaseServiceCategoryRepository(this._client);

  final SupabaseClient _client;

  /// What every server keeps of a category.
  static const _names = 'id, code, label, sort_order, built_in, retired_at';

  /// What makes it an activity, on a server that keeps activities.
  static final _activity = ['variant', 'words', for (final rule in ActivityRule.values) rule.column].join(', ');

  /// The categories with their activity; on a server from before the activities the names alone.
  @override
  Future<List<ServiceCategory>> categories(String workspaceId) async {
    final List<Map<String, Object?>> rows;
    try {
      rows = await _rows(workspaceId, '$_names, $_activity');
    } on Object catch (e, st) {
      if (serverErrorCode(e) != PgCode.undefinedColumn) rethrow;
      TraceLogger.instance.warn('money', 'the server keeps no activities', error: e, stackTrace: st);
      return [
        for (final row in await _rows(workspaceId, _names))
          ServiceCategory.fromJson(row).copyWith(activity: const ServiceActivity(roomIds: null, practitionerIds: null)),
      ];
    }
    if (rows.isEmpty) return const [];
    final (rooms, people) = await (
      _links(workspaceId, 'service_category_rooms', 'room_id'),
      _links(workspaceId, 'service_category_practitioners', 'practitioner_id'),
    ).wait;
    return [
      for (final row in rows)
        if (ServiceCategory.fromJson(row) case final category)
          category.copyWith(
            activity: serviceActivityFromJson(row).withPlaces(
              roomIds: rooms == null ? null : rooms[category.id] ?? const {},
              practitionerIds: people == null ? null : people[category.id] ?? const {},
            ),
          ),
    ];
  }

  /// The categories of [workspaceId] with [columns], in the business's order.
  Future<List<Map<String, Object?>>> _rows(String workspaceId, String columns) => fetchAllPages(
    table: 'service_categories',
    build: () => _client.from('service_categories')
        .select(columns)
        .eq('workspace_id', workspaceId)
        .order('sort_order', ascending: true)
        .order('code', ascending: true),
  );

  /// What [table] links to each category of [workspaceId]. Null when it could not be read: the names of the categories are
  /// then still shown, and nobody takes the lists for empty.
  Future<Map<String, Set<String>>?> _links(String workspaceId, String table, String column) async {
    try {
      final rows = await fetchAllPages(
        table: table,
        build: () => _client.from(table)
            .select('category_id, $column')
            .eq('workspace_id', workspaceId)
            .order('category_id', ascending: true)
            .order(column, ascending: true),
      );
      final linked = <String, Set<String>>{};
      for (final row in rows) {
        (linked[row['category_id'] as String] ??= {}).add(row[column] as String);
      }
      return linked;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', '$table not read', error: e, stackTrace: st);
      return null;
    }
  }

  @override
  Future<ServiceCategory> save(
    String workspaceId, {
    String? id,
    required String label,
    int? sortOrder,
    Map<String, Object?> activity = const {},
    required String requestId,
  }) async {
    final raw = await _client.rpc<Object?>('service_category_save_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_category': <String, Object?>{'id': ?id, 'label': label, 'sort_order': ?sortOrder, ...activity},
    });
    return ServiceCategory.fromJson(raw).copyWith(activity: serviceActivityFromJson(raw));
  }

  @override
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId}) async {
    await _client.rpc<Object?>('service_category_retire_v1', params: {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_id': id,
      'p_retired': retired,
    });
  }
}
