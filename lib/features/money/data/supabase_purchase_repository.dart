// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../../../core/data/server_names.dart';
import '../domain/purchase.dart';
import '../domain/to_pay.dart';

/// The purchase documents and their RPCs (0461). The tables are read under
/// row level security (a member sees their own, a manager all); every write
/// goes through an RPC that derives actor, state and totals.
class SupabasePurchaseRepository implements PurchaseRepository {
  const SupabasePurchaseRepository(this._client);

  final SupabaseClient _client;

  /// The most rows the server answers at once.
  static const _payablePageSize = 200;

  @override
  Future<List<PurchaseSummary>> fetchPurchases(String workspaceId) async {
    // #3070 — every page, whatever the server's row cap: a supplier's printed
    // cost is a sum, and a short list would understate it without a word.
    final rows = await fetchAllPages(
      table: ServerTable.purchaseDocuments,
      build: () => _client
          .from(ServerTable.purchaseDocuments)
          .select(
            'id, kind, state, category, original_reference, currency, '
            'received_on, original_date, legacy_qualification, supplier_id, category_id, original_document_id, gives_way_to, '
            'purchase_lines(gross_cents, net_cents, tax_cents, tax_rate_percent, recoverable_tax_cents, recognition_kind), '
            'purchase_sources(id)',
          )
          .eq('workspace_id', workspaceId)
          .order('created_datetime', ascending: false)
          .order('id', ascending: true),
    );
    return purchasesWithWithdrawals([for (final r in rows) PurchaseSummary.fromRow(r)]);
  }

  /// The document in one call: `purchase_detail_v1` names its expense category id beside its label, so the detail
  /// needs no second read of the purchase row.
  @override
  Future<PurchaseDetail> fetchDetail(
    String workspaceId,
    String purchaseId,
  ) async {
    final json = await _client.rpc<Object?>(
      'purchase_detail_v1',
      params: {'p_workspace_id': workspaceId, 'p_purchase_id': purchaseId},
    );
    return PurchaseDetail.fromJson(json);
  }

  @override
  Future<void> linkInboxDocument(
    String workspaceId,
    String purchaseId, {
    required int revision,
    required String documentId,
    required String requestId,
  }) => _client.rpc<Object?>(
    'link_purchase_source_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_purchase_id': purchaseId,
      'p_source_kind': 'inbox',
      'p_source_id': documentId,
      'p_revision': revision,
      'p_request_id': requestId,
    },
  );

  @override
  Future<String?> purchaseFiledFrom(
    String workspaceId, {
    required String sourceKind,
    required String sourceId,
  }) async {
    final row = await _client
        .from('purchase_sources')
        .select('purchase_id')
        .eq('workspace_id', workspaceId)
        .eq('source_kind', sourceKind)
        .eq('source_id', sourceId)
        .maybeSingle();
    return row == null
        ? null
        : JsonReader(row, context: 'purchase_sources').string('purchase_id');
  }

  /// #5207 -- the purchase each of [sourceIds] is the evidence of; one
  /// source funds one purchase (0461), so the read is bounded by the ids.
  Future<Map<String, String>> purchasesFiledFrom(
    String workspaceId, {
    required String sourceKind,
    required List<String> sourceIds,
  }) async {
    if (sourceIds.isEmpty) return const {};
    final rows = await _client
        .from('purchase_sources')
        .select('source_id, purchase_id')
        .eq('workspace_id', workspaceId)
        .eq('source_kind', sourceKind)
        .inFilter('source_id', sourceIds)
        .limit(sourceIds.length);
    final funded = <String, String>{};
    for (final row in rows) {
      final r = JsonReader(row, context: 'purchase_sources');
      funded[r.string('source_id')] = r.string('purchase_id');
    }
    return funded;
  }

  /// Every page, newest first. A workspace's claims are few; the cap stops a
  /// server that never ends its cursor.
  @override
  Future<List<PayableRow>> fetchPayables(
    String workspaceId, {
    CreditorKind? kind,
  }) async {
    final rows = <PayableRow>[];
    String? afterCreated;
    String? afterId;
    // Read to the end: a bill missing here would look like one with nothing open. Each cursor lies behind the one before.
    while (true) {
      final json = await _client.rpc<Object?>(
        'purchase_payables_page_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_creditor_kind': ?kind?.wire,
          'p_limit': _payablePageSize,
          'p_after_created': ?afterCreated,
          'p_after_id': ?afterId,
        },
      );
      final r = JsonReader.of(json, context: 'purchase_payables_page_v1');
      rows.addAll([for (final o in r.list('rows')) PayableRow.fromJson(o)]);
      final next = r.objectOrNull('next');
      if (next == null) return rows;
      if (next.string('id') == afterId) throw StateError('the list of payables does not go on');
      afterCreated = next.string('created');
      afterId = next.string('id');
    }
  }

  @override
  Future<ToPayPage> fetchToPay(String workspaceId, ToPayQuestion question, {ToPayCursor? after}) async => ToPayPage.fromJson(
    await _client.rpc<Object?>(
      'purchase_payables_page_v2',
      params: {
        'p_workspace_id': workspaceId,
        'p_list': question.list.wire,
        'p_creditor_kind': ?question.kind?.wire,
        'p_supplier_id': ?question.supplierId,
        'p_after_day': ?after?.day,
        'p_after_created': ?after?.created,
        'p_after_id': ?after?.id,
      },
    ),
  );

  @override
  Future<PurchaseObligation> recordReimbursement(
    String workspaceId,
    ReimbursementCommand command,
  ) async {
    final json = await _client.rpc<Object?>(
      command.creditorKind == CreditorKind.supplier
          ? 'record_supplier_payment_v1'
          : 'record_member_reimbursement_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_obligation_id': command.obligationId,
        'p_amount_cents': command.amountCents,
        'p_revision': command.revision,
        'p_request_id': command.requestId,
        'p_paid_on': isoDay(command.paidOn),
        'p_method': command.method.wire,
        'p_reference': command.reference,
      },
    );
    return PurchaseObligation.fromJson(
      JsonReader.of(
        json,
        context: 'record_member_reimbursement_v1',
      ).raw('obligation'),
    );
  }

  @override
  Future<PurchaseObligation> offsetClaim(
    String workspaceId,
    ClaimOffset offset,
  ) async {
    final json = await _client.rpc<Object?>(
      'offset_member_claim_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_obligation_id': offset.obligationId,
        'p_invoice_id': offset.invoiceId,
        'p_amount_cents': offset.amountCents,
        'p_revision': offset.revision,
        'p_request_id': offset.requestId,
        'p_note': offset.note,
      },
    );
    return PurchaseObligation.fromJson(
      JsonReader.of(json, context: 'offset_member_claim_v1').raw('obligation'),
    );
  }

  @override
  Future<PurchaseState> submitBill(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  ) async {
    final json = await _client.rpc<Object?>(
      'submit_purchase_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_purchase_id': purchaseId,
        'p_revision': revision,
        'p_request_id': requestId,
      },
    );
    return PurchaseState.of(
      JsonReader.of(json, context: 'submit_purchase_v1').string('state'),
    );
  }

  @override
  Future<PurchaseState> decideBill(
    String workspaceId,
    String purchaseId,
    int revision, {
    required bool approve,
    required String reason,
    required String requestId,
  }) async {
    final json = await _client.rpc<Object?>(
      'decide_purchase_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_purchase_id': purchaseId,
        'p_revision': revision,
        'p_approve': approve,
        'p_reason': reason,
        'p_request_id': requestId,
      },
    );
    return PurchaseState.of(
      JsonReader.of(json, context: 'decide_purchase_v1').string('state'),
    );
  }

  @override
  Future<PurchaseState> applyCreditNote(
    String workspaceId,
    String purchaseId,
    int revision,
    String requestId,
  ) async {
    final json = await _client.rpc<Object?>(
      'apply_supplier_credit_note_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_credit_id': purchaseId,
        'p_revision': revision,
        'p_request_id': requestId,
      },
    );
    return PurchaseState.of(
      JsonReader.of(json, context: 'apply_supplier_credit_note_v1')
          .string('state'),
    );
  }

  @override
  Future<PurchaseState> takeBackCreditNote(
    String workspaceId,
    String purchaseId,
    int revision, {
    required String reason,
    required String requestId,
  }) async {
    final json = await _client.rpc<Object?>(
      'take_back_supplier_credit_note_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_credit_id': purchaseId,
        'p_revision': revision,
        'p_reason': reason,
        'p_request_id': requestId,
      },
    );
    return PurchaseState.of(JsonReader.of(json, context: 'take_back_supplier_credit_note_v1').string('state'));
  }

  @override
  Future<PurchaseObligation> useSupplierCredit(String workspaceId, SupplierCreditCommand command) async {
    final json = await _client.rpc<Object?>(
      'use_supplier_credit_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_credit_id': command.creditId,
        'p_obligation_id': command.obligationId,
        'p_revision': command.revision,
        'p_amount_cents': command.amountCents,
        'p_request_id': command.requestId,
      },
    );
    return PurchaseObligation.fromJson(
      JsonReader.of(json, context: 'use_supplier_credit_v1').raw('obligation'),
    );
  }

  @override
  Future<List<SupplierCredit>> fetchSupplierCredits(String workspaceId) async {
    final json = await _client.rpc<Object?>('supplier_credits_v1', params: {'p_workspace_id': workspaceId});
    return [
      for (final row in JsonReader.of(json, context: 'supplier_credits_v1').list('rows')) SupplierCredit.fromJson(row),
    ];
  }

  @override
  Future<PurchaseObligation> reverseAllocation(
    String workspaceId, {
    required String allocationId,
    required int revision,
    required String reason,
    required String requestId,
  }) async {
    final json = await _client.rpc<Object?>(
      'reverse_purchase_allocation_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_allocation_id': allocationId,
        'p_revision': revision,
        'p_reason': reason,
        'p_request_id': requestId,
      },
    );
    return PurchaseObligation.fromJson(
      JsonReader.of(
        json,
        context: 'reverse_purchase_allocation_v1',
      ).raw('obligation'),
    );
  }

  @override
  Future<PurchaseObligation> releaseHold(
    String workspaceId, {
    required String obligationId,
    required int revision,
    required String reason,
    required String requestId,
  }) async {
    final json = await _client.rpc<Object?>(
      'release_purchase_hold_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_obligation_id': obligationId,
        'p_revision': revision,
        'p_reason': reason.trim(),
        'p_request_id': requestId,
      },
    );
    return PurchaseObligation.fromJson(
      JsonReader.of(json, context: 'release_purchase_hold_v1').raw('obligation'),
    );
  }

  @override
  Future<String> saveDraft(
    String workspaceId,
    String requestId,
    PurchaseDraft draft,
  ) async {
    final json = await _client.rpc<Object?>(
      'save_purchase_draft_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': requestId,
        'p_expected_revision': draft.expectedRevision,
        'p_payload': draft.toPayload(),
      },
    );
    return JsonReader.of(
      json,
      context: 'save_purchase_draft_v1',
    ).string('purchase_id');
  }

  /// The category alone, through `set_purchase_category_v1`: the draft save would rewrite every field from what it is
  /// sent. The answer is the server's, read back as it stands.
  @override
  Future<PurchaseCategorySet> setBillCategory(
    String workspaceId,
    String requestId,
    PurchaseBillCategoryChange change,
  ) async {
    final json = await _client.rpc<Object?>(
      'set_purchase_category_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_document_id': change.purchaseId,
        'p_category_id': change.categoryId,
        'p_revision': change.expectedRevision,
        'p_request_id': requestId,
      },
    );
    final r = JsonReader.of(json, context: 'set_purchase_category_v1');
    return (revision: r.integer('revision'), categoryId: r.stringOrNull('category_id'));
  }

  @override
  Future<DocumentExchangeRate?> fetchExchangeRate(
    String workspaceId,
    String purchaseId,
  ) async {
    final row = await _client
        .from('document_exchange_rates')
        .select(_rateColumns)
        .eq('workspace_id', workspaceId)
        .eq('document_kind', 'purchase')
        .eq('document_id', purchaseId)
        .maybeSingle();
    return row == null ? null : DocumentExchangeRate.fromRow(row);
  }

  /// The rate as text: a numeric read as a JSON number would pass through a
  /// double.
  static const _rateColumns =
      'document_id, currency, functional_currency, rate::text, rate_date, '
      'source, revision';

  @override
  Future<DocumentExchangeRate> recordExchangeRate(
    String workspaceId,
    String purchaseId,
    ExchangeRateEntry entry,
  ) async {
    final json = await _client.rpc<Object?>(
      'record_purchase_exchange_rate_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_purchase_id': purchaseId,
        'p_rate': entry.rate.toString(),
        'p_rate_date': isoDay(entry.rateDate),
        'p_source': entry.source,
      },
    );
    return DocumentExchangeRate.fromRow(
      JsonReader.of(json, context: 'record_purchase_exchange_rate_v1').json,
    );
  }

  @override
  Future<List<String>> fetchExchangeRateSources() async {
    final rows = await fetchConfigurationList(table: 'exchange_rate_sources', build: () => _client
        .from('exchange_rate_sources')
        .select('code')
        .eq('active', true)
        .order('sort_order', ascending: true)
        .order('code', ascending: true));
    return [
      for (final r in rows)
        JsonReader(r, context: 'exchange_rate_sources').string('code'),
    ];
  }
}
