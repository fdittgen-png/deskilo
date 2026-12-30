// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async' show unawaited;

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/till_day.dart';
import '../domain/till_drawer.dart';
import 'tse_lifecycle.dart' show sweepTse;
import 'tse_signed_command.dart';

/// #4367 -- the till sessions' commands and the table reads behind the port. A refusal is thrown as the server sent it
/// (`knownRefusalText` and the drawer's own words read its code and reason); an answer of the wrong shape throws.
/// The table of the till sessions, read by this file and by the counter's book.
const String counterTillSessionsTable = 'counter_till_sessions';

class SupabaseTillDrawer implements TillDrawerPort {
  SupabaseTillDrawer(this._client, {this.release, this.signsSales});

  final SupabaseClient _client;

  /// #4932 -- the release this app runs: a session opens for it, and keeps it.
  final Future<String> Function()? release;

  /// Whether the tills of a business may hold sales for the signing service. True as long as nobody knows better: an
  /// open transaction nobody cancels is worse than one call too many.
  final bool Function(String workspaceId)? signsSales;

  /// Whether a close in [workspaceId] is followed by the sweep. An answer that fails counts as unknown, so it is: the
  /// session is closed by then, and a failure here must not read as a failed close.
  bool _sweepsAfterClose(String workspaceId) {
    try {
      return signsSales?.call(workspaceId) ?? true;
    } on Object catch (e, stack) {
      TraceLogger.instance.warn('money', 'whether the till signs its sales was not known', error: e, stackTrace: stack);
      return true;
    }
  }

  Future<Object?> _call(String fn, Map<String, Object?> params) async {
    try {
      return await _client.rpc<Object?>(fn, params: params);
    } on PostgrestException catch (e, stack) {
      TraceLogger.instance.warn('money', 'the drawer was refused: ${e.code}', stackTrace: stack);
      rethrow;
    }
  }

  @override
  Future<List<DrawerTill>> tills(String workspaceId) async {
    final tills = await _client.from('counter_tills').select('id, name, active, site_id, denominations, receipt_offer, drawer_transport, selling_place_id').eq('workspace_id', workspaceId).order('name', ascending: true);
    final sessions = await fetchAllPages(
      table: counterTillSessionsTable,
      build: () => _client.from(counterTillSessionsTable).select('id, till_id, float_minor, opened_by_member_id').eq('workspace_id', workspaceId).eq('state', 'open').order('id', ascending: true),
    );
    final open = {for (final s in sessions.map(drawerSessionFromRow)) s.tillId: s};
    return [
      for (final t in tills) DrawerTill.fromJson(t, session: open[(t as Map)['id']]),
    ];
  }

  @override
  Future<DrawerTill> saveTill(String workspaceId, {required String requestId, required DrawerTillEdit till}) async =>
      DrawerTill.saved(await _call('counter_till_save_v3', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_till_id': till.tillId,
        'p_name': till.name,
        'p_site_id': till.siteId,
        'p_active': till.active,
        'p_selling_place_id': till.sellingPlaceId,
        // #4631 -- a setting left out stays as it is; one sent as null goes back to the device
        'p_settings': {
          'denominations': ?till.settings.denominations,
          if (till.settings.receiptOffer case final r?) 'receipt_offer': r.to?.name,
          if (till.settings.drawerTransport case final t?) 'drawer_transport': t.to?.name,
        },
      }));

  @override
  Future<TillSellingPlaces> sellingPlaces(String workspaceId) async =>
      TillSellingPlaces.fromJson(await _call('counter_selling_places_v1', {'p_workspace_id': workspaceId}));

  @override
  Future<DrawerOpened> openSession(String workspaceId, {required String requestId, required String tillId, required int floatMinor, Denominations? denominations}) async {
    final running = await release?.call() ?? '';
    return DrawerOpened.fromJson(await _call('counter_session_open_v1', {
      'p_workspace_id': workspaceId,
      'p_request_id': requestId,
      'p_till_id': tillId,
      'p_float_minor': floatMinor,
      'p_denominations': denominations?.toJson(),
      if (running.isNotEmpty) 'p_release': running,
    }));
  }

  @override
  Future<List<CashReason>> cashReasons(String workspaceId) async {
    final rows = await fetchConfigurationList(
      table: 'counter_cash_reasons',
      build: () => _client.from('counter_cash_reasons').select('code, builtin, name, processes, archived, sort_order').eq('workspace_id', workspaceId).order('sort_order', ascending: true).order('code', ascending: true),
    );
    return [for (final r in rows) CashReason.fromJson(r)];
  }

  @override
  Future<CashReason> saveCashReason(String workspaceId, {String? code, required String name, required Set<CashReasonProcess> processes, int? position, bool? archived}) async =>
      CashReason.fromJson(await _call('counter_cash_reason_save_v1', {
        'p_workspace_id': workspaceId,
        'p_code': code,
        'p_name': name,
        'p_processes': [for (final p in processes) p.wire],
        'p_sort_order': position,
        'p_archived': archived,
      }));

  @override
  Future<List<TillCategory>> tillCategories(String workspaceId) async {
    final rows = await fetchConfigurationList(
      table: 'till_categories',
      build: () => _client.from('till_categories').select('code, name, sort_order, archived').eq('workspace_id', workspaceId).order('sort_order', ascending: true).order('code', ascending: true),
    );
    return [for (final r in rows) TillCategory.fromJson(r)];
  }

  @override
  Future<TillCategory> saveTillCategory(String workspaceId, {String? code, required String name, int? position, bool? archived}) async =>
      TillCategory.fromJson(await _call('till_category_save_v1', {
        'p_workspace_id': workspaceId,
        'p_code': code,
        'p_name': name,
        'p_sort_order': position,
        'p_archived': archived,
      }));

  /// #4614 -- cash paid in or out of a German till the TSE has not signed yet is signed once and recorded once more.
  @override
  Future<DrawerEntryMade> cashEntry(String workspaceId, {required String requestId, required String sessionId, required DrawerEntry entry}) async =>
      DrawerEntryMade.fromJson(await tseSignedCommand(_client, workspaceId,
          command: () => _call('counter_cash_entry_v1', {
                'p_workspace_id': workspaceId,
                'p_request_id': requestId,
                'p_session_id': sessionId,
                'p_kind': entry.kind,
                'p_amount_minor': entry.amountMinor,
                'p_reason': entry.reason,
                'p_purchase_document_id': entry.purchaseDocumentId,
              }),
          ask: {
            'transfer': {
              'request_id': requestId,
              'call': {
                'kind': entry.kind,
                'session_id': sessionId,
                'amount_minor': entry.amountMinor,
                'reason': entry.reason,
                'purchase_document_id': entry.purchaseDocumentId,
              },
            },
          },
          what: 'the cash entry'));

  @override
  Future<DrawerCash> expected(String workspaceId, {required String sessionId}) async =>
      DrawerCash.fromJson(await _call('counter_session_expected_v1', {'p_workspace_id': workspaceId, 'p_session_id': sessionId}));

  /// #4931 -- the close marks a German sale left as a draft for its TSE cancellation; the sweep then closes it at the TSE
  /// without holding up the close. A business that signs no sales is not swept ([signsSales]).
  @override
  Future<DrawerClosed> closeSession(String workspaceId, {required String requestId, required String sessionId, required DrawerCount count, String? approvalId}) async {
    final closed = DrawerClosed.fromJson(await _call('counter_session_close_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_session_id': sessionId,
        'p_counted_minor': count.countedMinor,
        'p_denominations': count.denominations?.toJson(),
        'p_difference_reason': count.differenceReason,
        'p_banked_minor': count.bankedMinor,
        'p_approval_id': ?approvalId,
        if (count.unsent case final unsent?) ...{
          'p_closed_with_unsent': true,
          'p_unsent_count': unsent.count,
          'p_unsent_minor': unsent.minor,
        },
      }));
    if (_sweepsAfterClose(workspaceId)) unawaited(sweepTse(_client, workspaceId));
    return closed;
  }

  @override
  Future<List<DayCloseRow>> dayCloses(String workspaceId) async {
    final rows = await _client.from('counter_day_closes').select('id, number, business_date').eq('workspace_id', workspaceId).order('business_date', ascending: false);
    return [for (final r in rows) DayCloseRow.fromJson(r)];
  }

  @override
  Future<DayReport> closeDay(String workspaceId, {required String requestId, String? siteId, required String businessDate}) async =>
      DayReport.fromJson(await _call('counter_day_close_v1', {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_site_id': siteId,
        'p_business_date': businessDate,
      }));

  @override
  Future<DayReport> dayReport(String workspaceId, {required String dayCloseId}) async =>
      DayReport.fromJson(await _call('counter_day_report_v1', {'p_workspace_id': workspaceId, 'p_day_close_id': dayCloseId}));
}
