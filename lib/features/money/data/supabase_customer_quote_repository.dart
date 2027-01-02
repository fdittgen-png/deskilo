// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 (cut 2) -- customer quotes over the RPCs of 0828. A server refusal
// becomes a typed [QuoteRefusal]; a transport failure passes through untouched
// (a write is never retried here: the screen offers the retry).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/codes/dk_code.dart';
import '../domain/customer_quote.dart';
import 'quote_refusals.dart';
import 'refusal_facts.dart';
import 'sales_list_reader.dart';
import 'supabase_standalone_invoice_commands.dart' show setDocumentPaymentTermsRpc;

class SupabaseCustomerQuoteRepository implements CustomerQuoteRepository {
  SupabaseCustomerQuoteRepository(this._client);

  final SupabaseClient _client;

  /// The list, a page at a time.
  late final _pages = SalesListReader<CustomerQuote, CustomerQuoteRow>(
    function: 'customer_quotes_page_v1',
    askPage: (params) async => SalesListPage.fromJson(
      await asQuoteRefusal(() => _client.rpc<Object?>('customer_quotes_page_v1', params: params)),
      key: 'quotes',
      row: CustomerQuoteRow.fromJson,
    ),
    askWhole: quotes,
    pageOf: quotePageOf,
  );

  @override
  Future<SalesListPage<CustomerQuoteRow>> quotesPage(
    String workspaceId,
    SalesListQuery query, {
    Map<String, Object?>? after,
    int limit = salesListPageSize,
    SalesListKnown known = nothingKnown,
    bool fresh = true,
  }) =>
      _pages.page(workspaceId, query, after: after, limit: limit, known: known, fresh: fresh);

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
            ...input.toWire(),
            // only a new quote is made by a request; one that is there is found by its id and its version
            if (quoteId == null) 'p_request_id': ?input.requestId,
          },
        ),
      ),
    );
    // #4712 -- the terms the quote names, on the draft just saved (1114)
    final terms = input.terms;
    if (terms != null) {
      await afterFirstWrite(
        () => asQuoteRefusal(
          () => _client.rpc<Object?>(
            setDocumentPaymentTermsRpc,
            params: {
              'p_workspace_id': workspaceId,
              'p_document': 'quote',
              'p_document_id': saved.quoteId,
              'p_profile_id': terms.profileId,
            },
          ),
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
