// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A document the e-invoicing platform handed over or a person uploaded as a PDF (`einvoice_deliveries`): how it stands,
// why it is not in the inbox, and what can be done with it.
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'einvoice_upload.dart';
import 'inbound_einvoice.dart';

export 'einvoice_upload.dart';

/// How an arrived document stands.
enum DeliveryState {
  /// It was not read yet.
  waiting('waiting'),

  /// It is in the inbox.
  filed('filed'),

  /// A person decides whether it belongs in the inbox.
  setAside('set_aside'),

  /// Its data cannot be read; the original can be opened where one came.
  unreadable('unreadable'),

  /// A state a newer server writes: nothing is offered for it.
  unknown('');

  const DeliveryState(this.wire);

  /// The key the server writes.
  final String wire;

  /// The state a stored key means.
  static DeliveryState of(Object? key) => values.firstWhere((s) => s.wire == key, orElse: () => unknown);
}

/// Why a document is set aside or cannot be read.
enum DeliveryReason {
  alreadyHere('already_here'),
  otherCompany('other_company'),
  tooLarge('too_large'),
  empty('empty'),
  notAvailable('not_available'),
  notDelivered('not_delivered'),
  unknownType('unknown_type'),
  noData('no_data'),
  notProcessed('not_processed'),
  encoding('encoding'),
  totalsDiffer('totals_differ'),
  notXml('not_xml'),
  unsupportedRoot('unsupported_root'),
  missingField('missing_field'),
  unknownCurrency('unknown_currency'),
  tooManyDecimals('too_many_decimals'),

  /// A reason a newer server gives.
  unknown('');

  const DeliveryReason(this.wire);

  /// The key the server writes.
  final String wire;

  /// The reason a stored key means; null where there is none.
  static DeliveryReason? of(Object? key) =>
      key == null ? null : values.firstWhere((r) => r.wire == key, orElse: () => unknown);

  /// What the parser's own [problem] is called on the server.
  static DeliveryReason ofProblem(InboundEInvoiceProblem problem) => switch (problem) {
    InboundEInvoiceProblem.notXml => notXml,
    InboundEInvoiceProblem.unsupportedRoot => unsupportedRoot,
    InboundEInvoiceProblem.missingField => missingField,
    InboundEInvoiceProblem.unknownCurrency => unknownCurrency,
    InboundEInvoiceProblem.tooManyDecimals => tooManyDecimals,
  };
}

/// One arrived document that is not in the inbox, without its bytes.
class EInvoiceDelivery {
  const EInvoiceDelivery({
    required this.id,
    required this.state,
    this.fileName = '',
    this.arrivedAt,
    this.reason,
    this.hasFile = true,
  });

  /// Reads a row of `einvoice_deliveries`.
  factory EInvoiceDelivery.fromRow(Object? raw) {
    final r = JsonReader.of(raw, context: 'einvoice_deliveries');
    return EInvoiceDelivery(
      id: r.string('id'),
      state: DeliveryState.of(r.stringOrNull('state')),
      fileName: r.stringOr('file_name'),
      arrivedAt: DateTime.tryParse(r.stringOr('arrived_at')),
      reason: DeliveryReason.of(r.stringOrNull('reason')),
      // the hash is of the original: without one nothing usable came
      hasFile: r.stringOrNull('document_hash') != null,
    );
  }

  final String id;
  final DeliveryState state;

  /// What the supplier called the file; empty where the platform did not say.
  final String fileName;
  final DateTime? arrivedAt;

  /// Why it is set aside or unreadable; null while it waits.
  final DeliveryReason? reason;

  /// Whether there is an original to open.
  final bool hasFile;
}

/// What an original is, as the server stored it: it alone gives a saved file its ending.
enum DeliveryFileKind {
  xml('xml'),
  pdf('pdf'),

  /// Neither of the two, or nothing the server could tell.
  other('bin');

  const DeliveryFileKind(this.ending);

  /// The ending of a saved file, without the dot.
  final String ending;

  /// The kind the server calls [wire].
  static DeliveryFileKind of(String? wire) => switch (wire) {
    'xml' => xml,
    'pdf' => pdf,
    _ => other,
  };
}

/// The original of one arrived document.
class EInvoiceDeliveryFile {
  const EInvoiceDeliveryFile({required this.kind, required this.bytes, this.sourceXml});

  /// What the original is.
  final DeliveryFileKind kind;

  /// Whether the original is a PDF: its data then stands in [sourceXml].
  bool get isPdf => kind == DeliveryFileKind.pdf;

  /// The original as it came; null when nothing usable did.
  final Uint8List? bytes;

  /// The invoice's data of a PDF; null for an XML, whose bytes are the invoice.
  final String? sourceXml;
}

/// How a document stands after an attempt to file it, and why.
typedef DeliveryOutcome = ({DeliveryState state, DeliveryReason? reason});

/// The documents that arrived for a business, from its platform or uploaded as a PDF, and the way of each into the inbox.
abstract interface class EInvoiceDeliveryRepository {
  /// The documents that are not in the inbox, the newest first; none for whoever may not see the finances.
  Future<List<EInvoiceDelivery>> fetchDeliveries(String workspaceId);

  /// Hands over a PDF a person uploads for the business; the server reads the invoice inside and stores it once. What it
  /// refuses is an answer; without an answer it throws.
  Future<EInvoiceUploadAnswer> uploadPdf(String workspaceId, {required String fileName, required Uint8List bytes});

  /// Whether the entry [documentId] of the business's inbox came from the platform and not from an upload.
  Future<bool> arrivedByPlatform(String workspaceId, String documentId);

  /// The original of one document.
  Future<EInvoiceDeliveryFile> fetchDeliveryFile(String deliveryId);

  /// Files a document with what was read of it. The server decides: one that is here already, or is addressed to
  /// another company, is set aside unless a person wants it filed [allTheSame].
  Future<DeliveryOutcome> fileDelivery(String deliveryId, InboundEInvoice parsed, {bool allTheSame = false});

  /// Says that a waiting document could not be read, and why.
  Future<DeliveryOutcome> markDeliveryUnreadable(String deliveryId, DeliveryReason reason);
}
