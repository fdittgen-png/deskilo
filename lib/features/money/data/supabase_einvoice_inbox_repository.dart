// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/codes/pg_code.dart';
import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/einvoice_inbox.dart';
import '../domain/inbound_einvoice.dart';
import 'einvoice_upload_answer.dart';
import 'send_e_invoice_call.dart';
import 'supabase_purchase_repository.dart';

/// #2358 — the inbox table and its three RPCs (0415).
class SupabaseEInvoiceInboxRepository implements EInvoiceInboxRepository {
  const SupabaseEInvoiceInboxRepository(this._client, this._purchases);

  final SupabaseClient _client;
  final SupabasePurchaseRepository _purchases;

  @override
  Future<List<InboxDocument>> fetchInbox(String workspaceId) async {
    final rows = await _inboxRows(workspaceId);
    final documents = [for (final r in rows) InboxDocument.fromRow(r)];
    if (documents.isEmpty) return documents;
    // #5207 -- the purchase each document is the evidence of, read under
    // the purchases' own policy (one source funds one purchase, 0461).
    final funded = await _purchases.purchasesFiledFrom(
      workspaceId,
      sourceKind: 'inbox',
      sourceIds: [for (final d in documents) d.id],
    );
    return [
      for (final d in documents) d.copyWith(purchaseId: funded[d.id]),
    ];
  }

  /// The newest rows of the inbox. A server without the linked channel lacks its columns: it is asked again without them.
  Future<List<Object?>> _inboxRows(String workspaceId) async {
    const known =
        'id, invoice_number, issue_date, currency, supplier_name, '
        'gross_cents, status, document_type, reject_reason, supplier_id, '
        'net_cents, tax_cents, due_date, suppliers(supplier_number)';
    Future<List<Object?>> read(String columns) => _client
        .from('einvoice_inbox')
        .select(columns)
        .eq('workspace_id', workspaceId)
        .order('issue_date', ascending: false)
        .limit(100);
    try {
      const linked = '$known, origin, source_invoice_id, syntax, check_reasons';
      try {
        return await read('$linked, same_number_as');
      } on Object catch (e, st) {
        if (serverErrorCode(e) != PgCode.undefinedColumn) rethrow;
        TraceLogger.instance.warn('money', 'this server does not say what differs', error: e, stackTrace: st);
        return await read(linked);
      }
    } on Object catch (e, st) {
      if (serverErrorCode(e) != PgCode.undefinedColumn) rethrow;
      TraceLogger.instance.warn('money', 'this server delivers no invoices of linked businesses', error: e, stackTrace: st);
      return read(known);
    }
  }

  @override
  Future<LinkedInvoiceEntry> fetchEntry(String documentId) async => LinkedInvoiceEntry.of(
    await _client.rpc<Object?>('einvoice_inbox_entry_v1', params: {'p_inbox_id': documentId}),
  );

  @override
  Future<TakenOver> takeOver(String workspaceId, String documentId, PurchaseDraft draft, String requestId) async {
    final r = JsonReader.of(
      await _client.rpc<Object?>(
        'take_over_einvoice_v1',
        params: {
          'p_workspace_id': workspaceId,
          'p_inbox_id': documentId,
          'p_payload': draft.toPayload(),
          'p_request_id': requestId,
        },
      ),
      context: 'take_over_einvoice_v1',
    );
    return (purchaseId: r.string('purchase_id'), created: r.boolOr('created', fallback: true));
  }

  @override
  Future<void> ingest(
    String workspaceId,
    String xml,
    InboundEInvoice parsed,
  ) async {
    await _client.rpc<Object?>(
      'ingest_einvoice',
      params: {
        'p_workspace_id': workspaceId,
        'p_syntax': parsed.syntax.name,
        'p_xml': xml,
        'p_parsed': parsed.toRpc(),
      },
    );
  }

  @override
  Future<List<InboxCandidate>> candidates(String documentId) async {
    final rows = await _client.rpc<List<Object?>>(
      'einvoice_match_candidates',
      params: {'p_inbox_id': documentId},
    );
    return [for (final r in rows) InboxCandidate.fromRow(r)];
  }

  @override
  Future<void> match(String documentId, String eventId) async {
    await _client.rpc<Object?>(
      'match_einvoice',
      params: {'p_inbox_id': documentId, 'p_event_id': eventId},
    );
  }

  /// Only the columns the app may read are named: the bytes come through their own function.
  @override
  Future<List<EInvoiceDelivery>> fetchDeliveries(String workspaceId) async {
    final rows = await _client
        .from('einvoice_deliveries')
        .select('id, state, reason, file_name, arrived_at, document_hash')
        .eq('workspace_id', workspaceId)
        .neq('state', DeliveryState.filed.wire)
        .order('arrived_at', ascending: false)
        .limit(200);
    return [for (final r in rows) EInvoiceDelivery.fromRow(r)];
  }

  /// Names the business, the action and the file, and never an invoice: a function that does not know the upload takes it
  /// for the sending of an invoice, and without one it sends nothing to anybody.
  @override
  Future<EInvoiceUploadAnswer> uploadPdf(
    String workspaceId, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    final said = await askSendEInvoice(_client, {
      'action': 'upload_pdf',
      'workspace_id': workspaceId,
      'file_name': fileName,
      'content_base64': base64Encode(bytes),
    });
    final answer = eInvoiceUploadFromAnswer(said.status, said.body);
    if (answer != null) return answer;
    Error.throwWithStackTrace(
      FunctionException(status: said.status, details: said.body, reasonPhrase: said.reason),
      said.trace ?? StackTrace.current,
    );
  }

  @override
  Future<bool> arrivedByPlatform(String workspaceId, String documentId) async => (await _client
          .from('einvoice_deliveries')
          .select('id')
          .eq('workspace_id', workspaceId)
          .neq('provider', 'upload')
          .eq('inbox_id', documentId)
          .limit(1))
      .isNotEmpty;

  @override
  Future<EInvoiceDeliveryFile> fetchDeliveryFile(String deliveryId) async {
    final r = JsonReader.of(
      await _client.rpc<Object?>('einvoice_delivery_file_v1', params: {'p_delivery_id': deliveryId}),
      context: 'einvoice_delivery_file_v1',
    );
    final content = r.stringOrNull('content_base64');
    return EInvoiceDeliveryFile(
      kind: DeliveryFileKind.of(r.stringOrNull('file_type')),
      // the server breaks its base64 into lines
      bytes: content == null ? null : base64.decode(content.replaceAll(RegExp(r'\s'), '')),
      sourceXml: r.stringOrNull('source_xml'),
    );
  }

  @override
  Future<DeliveryOutcome> fileDelivery(String deliveryId, InboundEInvoice parsed, {bool allTheSame = false}) async =>
      _outcome(
        await _client.rpc<Object?>(
          'einvoice_delivery_file_into_inbox_v1',
          params: {
            'p_delivery_id': deliveryId,
            'p_syntax': parsed.syntax.name,
            'p_parsed': parsed.toRpc(),
            'p_all_the_same': allTheSame,
          },
        ),
      );

  @override
  Future<DeliveryOutcome> markDeliveryUnreadable(String deliveryId, DeliveryReason reason) async => _outcome(
    await _client.rpc<Object?>(
      'einvoice_delivery_unreadable_v1',
      params: {'p_delivery_id': deliveryId, 'p_reason': reason.wire},
    ),
  );

  /// How a document stands, as both ways of deciding it answer.
  static DeliveryOutcome _outcome(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice delivery');
    return (state: DeliveryState.of(r.stringOrNull('state')), reason: DeliveryReason.of(r.stringOrNull('reason')));
  }

  @override
  Future<List<EInvoiceOriginal>> fetchOriginals(
    String workspaceId, {
    EInvoiceOriginal? after,
    required int limit,
  }) async {
    final rows = await _client.rpc<List<Object?>>(
      'einvoice_originals_v1',
      params: {
        'p_workspace_id': workspaceId,
        'p_after_table': after?.table,
        'p_after_id': after?.id,
        'p_limit': limit,
      },
    );
    return [for (final r in rows) EInvoiceOriginal.fromRow(r)];
  }

  /// A document that arrived is kept in its bytes, an entry of the inbox as its text, which is UTF-8 in an uploaded file.
  @override
  Future<Uint8List?> fetchOriginalBytes(EInvoiceOriginal original) async {
    switch (original.table) {
      case EInvoiceOriginal.deliveries:
        return (await fetchDeliveryFile(original.id)).bytes;
      case EInvoiceOriginal.inbox:
        final r = JsonReader.of(
          await _client.rpc<Object?>('einvoice_inbox_file_v1', params: {'p_inbox_id': original.id}),
          context: 'einvoice_inbox_file_v1',
        );
        final xml = r.stringOrNull('source_xml');
        return xml == null ? null : utf8.encode(xml);
      case _:
        // a table of a newer server: the archive names the file as not read
        throw UnsupportedError('an original of an unknown table');
    }
  }

  @override
  Future<void> reject(String documentId, String reason) async {
    await _client.rpc<Object?>(
      'reject_einvoice',
      params: {'p_inbox_id': documentId, 'p_reason': reason},
    );
  }
}
