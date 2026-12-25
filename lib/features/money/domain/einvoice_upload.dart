// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's invoice that a person uploads as a PDF: what the server takes, and what it answers.
import 'dart:convert';
import 'dart:typed_data';

import 'einvoice_delivery.dart';

/// The longest PDF the server takes, in bytes (its own bound for every received original).
const int eInvoiceUploadMaxBytes = 10 * 1024 * 1024;

/// How many of a file's first bytes say what it is.
const int _headBytes = 1024;

/// Whether [bytes] are a PDF, by how they begin and not by the file's name. A byte order mark and blank lines before the
/// beginning are passed over, as the server does.
bool isPdfFile(Uint8List bytes) {
  final head = bytes.sublist(0, bytes.length < _headBytes ? bytes.length : _headBytes);
  final marked = head.length >= 3 && head[0] == 0xEF && head[1] == 0xBB && head[2] == 0xBF;
  return latin1.decode(marked ? head.sublist(3) : head).trimLeft().startsWith('%PDF-');
}

/// Why an uploaded PDF was not taken; nothing of it is stored then.
enum EInvoiceUploadRefusal {
  /// Its bytes are no PDF.
  notAPdf('not_a_pdf'),

  /// It is longer than [eInvoiceUploadMaxBytes].
  tooLarge('too_large'),

  /// The time to read it was over: the same file can be sent again.
  notProcessed('not_processed'),

  /// The person has not the rights, or no longer.
  notAllowed('not_allowed'),

  /// E-invoicing is off in the business.
  featureOff('feature_off'),

  /// The server could not store it.
  uploadFailed('upload_failed'),

  /// The server does not know the upload yet.
  notYet('');

  const EInvoiceUploadRefusal(this.wire);

  /// The key the server answers; empty where the app concludes it from another answer.
  final String wire;
}

/// What became of an uploaded PDF.
sealed class EInvoiceUploadAnswer {
  const EInvoiceUploadAnswer();
}

/// The server holds the document: it stands among the arrived ones, or in the inbox.
final class EInvoiceUploadStored extends EInvoiceUploadAnswer {
  const EInvoiceUploadStored(this.deliveryId, this.outcome);

  /// The document's id among the arrived ones.
  final String deliveryId;

  /// How it stands, and why.
  final DeliveryOutcome outcome;
}

/// The document was not taken.
final class EInvoiceUploadRefused extends EInvoiceUploadAnswer {
  const EInvoiceUploadRefused(this.refusal);

  final EInvoiceUploadRefusal refusal;
}
