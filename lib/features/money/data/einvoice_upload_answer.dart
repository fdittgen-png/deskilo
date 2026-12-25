// SPDX-License-Identifier: AGPL-3.0-or-later
import '../domain/einvoice_delivery.dart';

/// What a function of before the upload answers to it: it takes the unknown action for a sending, and refuses that at the
/// first thing it asks for. The function that knows the upload gives none of these answers to it.
const _answersOfBefore = {
  'not allowed to issue invoices in this workspace',
  'development_workspace',
  'not_configured',
  'invoice_id and content_base64 required',
};

/// Reads the answer of the function to an uploaded PDF, with its HTTP [status]. Only the shapes the upload answers with
/// are believed, and anything else that sounds like a success is none: the document would be lost unnoticed. Null: a
/// failure of another kind, for the caller to throw.
EInvoiceUploadAnswer? eInvoiceUploadFromAnswer(int status, Object? body) {
  final answer = body is Map ? body : const <Object?, Object?>{};
  final (id, error) = (answer['delivery_id'], answer['error']);
  if (status == 200) {
    return id is String && id.isNotEmpty && answer['state'] is String
        ? EInvoiceUploadStored(id, (state: DeliveryState.of(answer['state']), reason: DeliveryReason.of(answer['reason'])))
        : const EInvoiceUploadRefused(EInvoiceUploadRefusal.notYet);
  }
  // no function of that name, or one of before the upload
  if (status == 404 || _answersOfBefore.contains(error)) return const EInvoiceUploadRefused(EInvoiceUploadRefusal.notYet);
  for (final refusal in EInvoiceUploadRefusal.values) {
    if (refusal.wire.isNotEmpty && refusal.wire == error) return EInvoiceUploadRefused(refusal);
  }
  return switch (status) {
    // refused before the function read it, or refused to an assistant's access
    413 => const EInvoiceUploadRefused(EInvoiceUploadRefusal.tooLarge),
    403 => const EInvoiceUploadRefused(EInvoiceUploadRefusal.notAllowed),
    _ => null,
  };
}
