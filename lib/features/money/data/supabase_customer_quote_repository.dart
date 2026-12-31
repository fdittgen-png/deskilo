// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- customer quotes over the RPCs of 0828. A server refusal
// becomes a typed [QuoteRefusal]; a transport failure passes through untouched
// (a write is never retried here: the screen offers the retry).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/dk_code.dart';
import '../domain/customer_quote.dart';
import 'quote_refusals.dart';
import 'refusal_facts.dart';
import 'supabase_standalone_invoice_commands.dart' show setDocumentPaymentTermsRpc;

class SupabaseCustomerQuoteRepository implements CustomerQuoteRepository {
  const SupabaseCustomerQuoteRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<CustomerQuote>> quotes(String workspaceId) async {
    final rows = await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'customer_quotes_v1',
        params: {'p_workspace_id': workspaceId},
      ),
    );
    if (rows is! List) return const [];
    return [for (final row in rows) CustomerQuote.fromJson(row)];
  }

  @override
  Future<CustomerQuote> quote(String workspaceId, String quoteId) async =>
      CustomerQuote.fromJson(
        await asQuoteRefusal(
          () => _client.rpc<Object?>(
            'customer_quote_v1',
            params: {'p_workspace_id': workspaceId, 'p_quote_id': quoteId},
          ),
        ),
      );

  @override
  Future<QuoteSaved> saveDraft(
    String workspaceId, {
    required QuoteDraftInput input,
    String? quoteId,
    int? expectedVersion,
  }) async {
    final saved = QuoteSaved.fromJson(
      await asQuoteRefusal(
        () => _client.rpc<Object?>(
          'save_customer_quote_draft_v1',
          params: {
            'p_workspace_id': workspaceId,
            'p_quote_id': quoteId,
            'p_expected_version': expectedVersion,
            'p_subject': input.subjectId,
            'p_issued_on': input.issuedOn == null ? null : isoDay(input.issuedOn!),
            'p_valid_until': input.validUntil == null ? null : isoDay(input.validUntil!),
            'p_buyer_reference': input.buyerReference,
            'p_purchase_order': input.purchaseOrder,
            'p_notes': input.notes,
            'p_lines': [for (final l in input.lines) l.toDatedWire()],
            // named only when the save states a header: the server keeps the stored one otherwise
            if (input.header case final header?) 'p_header': header.toWire(),
          },
        ),
      ),
    );
    // #4712 -- the terms the quote names, on the draft just saved (1114)
    final terms = input.terms;
    if (terms != null) {
      await asQuoteRefusal(
        () => _client.rpc<Object?>(
          setDocumentPaymentTermsRpc,
          params: {
            'p_workspace_id': workspaceId,
            'p_document': 'quote',
            'p_document_id': saved.quoteId,
            'p_profile_id': terms.profileId,
          },
        ),
      );
    }
    return saved;
  }

  @override
  Future<QuoteSaved> amend(String workspaceId, String quoteId) async =>
      QuoteSaved.fromJson(
        await asQuoteRefusal(
          () => _client.rpc<Object?>(
            'amend_customer_quote_v1',
            params: {'p_workspace_id': workspaceId, 'p_quote_id': quoteId},
          ),
        ),
      );

  @override
  Future<QuoteSent> send(
    String workspaceId,
    String quoteId, {
    required int revision,
    required int version,
  }) async => QuoteSent.fromJson(
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'send_customer_quote_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          'p_revision': revision,
          'p_expected_version': version,
        },
      ),
    ),
  );

  @override
  Future<void> recordDecision(
    String workspaceId,
    String quoteId,
    QuoteDecisionInput decision,
  ) async {
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'record_customer_quote_decision_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          'p_revision': decision.revision,
          'p_decision': decision.accepted ? 'accepted' : 'declined',
          'p_decided_on': isoDay(decision.decidedOn),
          'p_source': decision.source,
          'p_evidence': decision.evidence,
        },
      ),
    );
  }

  @override
  Future<QuoteConversionPrep> prepareConversion(
    String workspaceId,
    String quoteId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async => QuoteConversionPrep.fromJson(
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'prepare_quote_conversion_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          'p_service_date': isoDay(serviceDate),
          'p_due_on': isoDay(dueOn),
        },
      ),
    ),
  );

  @override
  Future<QuoteConverted> convert(
    String workspaceId,
    String quoteId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async => QuoteConverted.fromJson(
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'convert_customer_quote_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          'p_draft_revision': draftRevision,
          'p_request_id': requestId,
          'p_reviewed_digest': reviewedDigest,
        },
      ),
    ),
  );

  @override
  Future<void> cancel(String workspaceId, String quoteId) async {
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'cancel_customer_quote_v1',
        params: {'p_workspace_id': workspaceId, 'p_quote_id': quoteId},
      ),
    );
  }

  @override
  Future<void> setAside(String workspaceId, String quoteId, {required String reason, required bool dropDrafts}) async {
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'set_aside_customer_quote_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_quote_id': quoteId,
          'p_reason': reason,
          'p_drop_drafts': dropDrafts,
        },
      ),
      // the refusal of a reason names its field in an object, not in the list of missing parts of a quote
      own: (code, details) => switch (code == DkCode.dkq06 ? refusalFacts(details)?.stringOrNull('field') : null) {
        final field? => QuoteRefusal(QuoteRefusalKind.incomplete, missing: [field]),
        null => null,
      },
    );
  }

  @override
  Future<void> discardDraft(String workspaceId, String quoteId) async {
    await asQuoteRefusal(
      () => _client.rpc<Object?>(
        'discard_customer_quote_draft_v1',
        params: {'p_workspace_id': workspaceId, 'p_quote_id': quoteId},
      ),
    );
  }
}
