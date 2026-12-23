// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 (A2) -- the standalone invoice commands over the server's RPCs
// (`save_standalone_invoice_draft_v1`, `preview_standalone_invoice_v1`,
// `issue_standalone_invoice_v1`, 0820). A write is never retried here: a lost
// answer is looked up by its request id. #4558 -- the credit note of an
// issued invoice (`issue_invoice_credit_note_v1`, 1043), the same way.
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/credit_note_check.dart';
import '../domain/previewed_document.dart';
import '../domain/standalone_invoice.dart';

/// #4712 -- the command that names a document's payment terms (1114), for an invoice draft here and a quote's draft in
/// [SupabaseCustomerQuoteRepository].
const setDocumentPaymentTermsRpc = 'set_document_payment_terms_v1';

class SupabaseStandaloneInvoiceCommands implements StandaloneInvoiceCommands {
  SupabaseStandaloneInvoiceCommands(this._client);

  final SupabaseClient _client;

  @override
  Future<StandaloneSaved> saveDraft({
    required String workspaceId,
    required StandaloneDraft draft,
  }) async {
    final saved = StandaloneSaved.fromJson(
      await _client.rpc<Object?>(
        'save_standalone_invoice_draft_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_draft_id': draft.draftId,
          'p_expected_revision': draft.revision,
          'p_subject': draft.subjectMemberId,
          'p_service_date': draft.serviceDay,
          'p_due_on': draft.dueDay,
          'p_buyer_reference': draft.buyerReference,
          'p_purchase_order': draft.purchaseOrder,
          'p_lines': draft.linesWire(),
        },
      ),
    );
    // #4712 -- the terms the invoice names, on the draft just saved (1114)
    final terms = draft.terms;
    if (terms != null) {
      await _client.rpc<Object?>(
        setDocumentPaymentTermsRpc,
        params: {
          'p_workspace_id': workspaceId,
          'p_document': 'invoice_draft',
          'p_document_id': saved.draftId,
          'p_profile_id': terms.profileId,
        },
      );
    }
    return saved;
  }

  @override
  Future<PreviewedDocument> preview({
    required String workspaceId,
    required String draftId,
    required int revision,
  }) async => PreviewedDocument.fromJson(
    await _client.rpc<Object?>(
      'preview_standalone_invoice_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_draft_id': draftId,
        'p_revision': revision,
      },
    ),
  );

  @override
  Future<StandaloneIssued> issue({
    required String workspaceId,
    required String draftId,
    required int revision,
    required String requestId,
  }) async => StandaloneIssued.fromJson(
    await _client.rpc<Object?>(
      'issue_standalone_invoice_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_draft_id': draftId,
        'p_revision': revision,
        'p_request_id': requestId,
      },
    ),
  );

  @override
  Future<StandaloneIssued> issueCreditNote({
    required String workspaceId,
    required String invoiceId,
    required String requestId,
    required List<({String lineId, String quantity})> lines,
    String? reason,
    CreditNoteGoods? goods,
  }) async => StandaloneIssued.fromJson(
    await _client.rpc<Object?>(
      'issue_invoice_credit_note_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_invoice_id': invoiceId,
        'p_request_id': requestId,
        'p_lines': [
          for (final l in lines) {'line_id': l.lineId, 'quantity': l.quantity},
        ],
        'p_reason': reason,
        'p_goods': goods?.toJson(),
      },
    ),
  );

  @override
  Future<CreditNotePreview> previewCreditNote({
    required String workspaceId,
    required String invoiceId,
    required List<({String lineId, String quantity})> lines,
    CreditNoteGoods? goods,
  }) async => CreditNotePreview.fromJson(
    await _client.rpc<Object?>(
      'preview_invoice_credit_note_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_invoice_id': invoiceId,
        'p_lines': [
          for (final l in lines) {'line_id': l.lineId, 'quantity': l.quantity},
        ],
        'p_goods': goods?.toJson(),
      },
    ),
  );
}
