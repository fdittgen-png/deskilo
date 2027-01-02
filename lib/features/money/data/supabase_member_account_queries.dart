// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/unreadable_rows.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/member_account.dart';
import '../domain/member_account_queries.dart';
import '../domain/statement.dart';
import '../domain/usage_record.dart';

/// #2591 C1 — the member's account, statement, ledger and usage records,
/// with their own client. The bodies are the ones that lived in the money
/// repository's part files.
class SupabaseMemberAccountQueries implements MemberAccountQueries {
  SupabaseMemberAccountQueries(this._client);

  final SupabaseClient _client;

  @override
  Future<MemberAccount> fetchMemberAccount(String memberId) async {
    final result = await _client.rpc<dynamic>(
      'member_account',
      params: {'p_member_id': memberId},
    );
    return MemberAccount.fromJson(Map<String, dynamic>.from(result as Map));
  }

  @override
  Future<UsageRead> readUsageRecords({
    required String workspaceId,
    required String period,
    String? memberId,
  }) async {
    final data = await _client.rpc<Object?>(
      'usage_records_read_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_period': period,
        'p_member_id': memberId,
      },
    );
    return UsageRead.fromRpc(data);
  }

  @override
  Future<Statement> fetchStatement(String memberId, String period) async {
    final result = await _client.rpc<dynamic>(
      'member_statement',
      params: {'p_member_id': memberId, 'p_period': period},
    ) as Map<String, dynamic>;
    // Parsing lives in the domain (Statement.fromRpc) so the #170
    // supplement-field tolerance is pure-Dart testable.
    return Statement.fromRpc(result);
  }

  @override
  Future<bool> hasRecordedMoney(String workspaceId) async {
    // The two tables 0399's guard reads, one row each at most.
    for (final table in const ['invoices', 'ledger_entries']) {
      final rows = await _client
          .from(table)
          .select('id')
          .eq('workspace_id', workspaceId)
          .limit(1);
      if (rows.isNotEmpty) return true;
    }
    return false;
  }

  @override
  Future<List<LedgerEntry>> fetchLedger(String memberId, {Set<String> joined = const {}}) async {
    final records = {memberId, ...joined}.toList();
    final rows = await fetchAllPages(table: 'ledger_entries', build: () => _client.from('ledger_entries')
        .select()
        .inFilter('member_id', records)
        .order('created_at', ascending: false)
        .order('id', ascending: true));
    // When this read fails, the ledger's fails with it: a rental would else be
    // shown as still owed, beside a balance that leaves it out.
    final invoiceOf = await _ownInvoices(records);
    return [
      for (final e in _counted(rows, ledgerArea(memberId), memberId))
        if (invoiceOf[e.id] case final number?) e.copyWith(ownInvoiceNumber: number) else e,
    ];
  }

  /// The number of the invoice each charge of [records] is on by itself, by
  /// the charge's ledger entry. A voided invoice has let its charges go.
  Future<Map<String, String>> _ownInvoices(List<String> records) async {
    final rows = await fetchAllPages(
      table: 'reservation_charges',
      build: () => _client
          .from('reservation_charges')
          .select('id, ledger_charge_id, invoices(number)')
          .inFilter('member_id', records)
          .not('invoice_id', 'is', null)
          .order('id', ascending: true),
    );
    return {
      for (final row in rows)
        if (JsonReader.of(row, context: 'invoiced rental') case final r)
          r.string('ledger_charge_id'):
              JsonReader.of(row['invoices'], context: 'invoice of a rental').string('number'),
    };
  }

  @override
  Future<List<LedgerEntry>> fetchWorkspaceLedger(String workspaceId) async {
    // #1310 S2 — paged; the whole ledger is an export read.
    final rows = await fetchAllPages(
      table: 'ledger_entries',
      build: () => _client
          .from('ledger_entries')
          .select()
          .eq('workspace_id', workspaceId)
          .order('created_at', ascending: false)
          .order('id', ascending: true),
    );
    return _counted(rows, ledgerArea('ws:$workspaceId'), workspaceId);
  }

  /// #3913 — the rows read, the skipped ones counted under [area] so the
  /// screens and the files that show the ledger say they are not complete.
  List<LedgerEntry> _counted(
    List<Map<String, Object?>> rows,
    String area,
    String scope,
  ) {
    final kept = <LedgerEntry>[];
    final left = <String, String>{};
    for (final row in rows) {
      final entry = _ledgerFromRow(row);
      if (entry != null) {
        kept.add(entry);
      } else {
        final r = JsonReader.of(row, context: 'ledger_entries');
        left[r.stringOr('id')] =
            'ledger ${r.stringOr('kind')}/${r.stringOr('category')}';
      }
    }
    UnreadableRows.instance.record(area, scope, left, scope: scope);
    return kept;
  }

  // #1148 — a ledger row whose kind or category this build does not
  // know is SKIPPED and traced, never mis-filed: reading a widened
  // category as "expense" would move money in the statement. Every
  // other list degrades to a fallback; money degrades to absence.
  LedgerEntry? _ledgerFromRow(Map<String, dynamic> row) {
    final kind = LedgerKind.values.asNameMap()[row['kind'] as String?];
    final category = LedgerCategory.values
        .asNameMap()[row['category'] as String?];
    if (kind == null || category == null) {
      TraceLogger.instance.warn(
        'money',
        "ledger row ${row['id']} skipped: unknown kind/category ${row['kind']}/${row['category']}",
      );
      return null;
    }
    return LedgerEntry(
      system: SystemColumns.fromRow(row),
      id: row['id'] as String,
      memberId: row['member_id'] as String,
      kind: kind,
      category: category,
      amountCents: row['amount_cents'] as int,
      description: row['description'] as String,
      period: row['period'] as String,
      createdAt: DateTime.parse(row['created_at'] as String),
      occurredOn: row['occurred_on'] == null
          ? null
          : DateTime.parse(row['occurred_on'] as String),
      allocationMode: row['allocation_mode'] as String? ?? 'legacy',
      textFacts: (row['text_facts'] as Map?)?.cast<String, Object?>(),
    );
  }
}
