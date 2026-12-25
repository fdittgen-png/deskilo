// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/einvoice_inbox.dart';
import '../../../features/money/domain/inbound_einvoice.dart';
import '../../codes/dk_code.dart';
import 'demo_pdf_invoice.dart';

/// #2358 — the supplier inbox in memory: a received document waits, a
/// decision is remembered. Demo has no filed expenses to match, so it
/// offers no candidate.
class FakeEInvoiceInboxRepository
    with DemoEInvoiceDeliveries, DemoEInvoiceOriginals
    implements EInvoiceInboxRepository {
  final List<InboxDocument> documents = [];

  /// #5207 -- the purchase a document is the evidence of; the Demo's
  /// purchases answer it (null: none is linked).
  String? Function(String documentId) evidenceOf = (_) => null;

  @override
  Future<List<InboxDocument>> fetchInbox(String workspaceId) async => [
    for (final d in documents)
      switch (evidenceOf(d.id)) {
        final purchase? => d.copyWith(purchaseId: purchase),
        null => d,
      },
  ];

  @override
  String addToInbox(InboundEInvoice parsed) {
    final id = 'demo-inbox-${documents.length + 1}';
    documents.insert(
      0,
      InboxDocument(
        id: id,
        number: parsed.number,
        issueDate: parsed.issueDate,
        currency: parsed.currency,
        supplierName: parsed.supplierName,
        grossCents: parsed.grossCents,
        status: InboxStatus.received,
        documentType: parsed.documentType,
        netCents: parsed.netCents,
        taxCents: parsed.taxCents,
        dueDate: parsed.dueDate,
      ),
    );
    return id;
  }

  @override
  Future<List<InboxCandidate>> candidates(String documentId) async => const [];

  @override
  Future<void> match(String documentId, String eventId) async {}

  @override
  Future<void> reject(String documentId, String reason) async {
    final i = documents.indexWhere((d) => d.id == documentId);
    if (i < 0) return;
    documents[i] = documents[i].copyWith(
      status: InboxStatus.rejected,
      rejectReason: reason,
    );
  }
}

// What the platform handed over, in memory, filed by the server's own rules: the very same document has one entry,
// totals that differ are unreadable, another company's document and one that is here already are set aside.

/// The numbers of one company as keys to compare, as the server's einvoice_company_keys gives them: 'vat:' and 'id:'
/// without spaces, marks and case. A French VAT number also gives its SIREN, a SIRET the SIREN it begins with.
Set<String> _companyKeys({String vatId = '', String legalId = ''}) {
  String plain(String s) => s.replaceAll(RegExp('[^A-Za-z0-9]'), '').toUpperCase();
  final french = RegExp(r'^FR[0-9A-Z]{2}([0-9]{9})$');
  final register = RegExp(r'^[A-Z]*([0-9]{9})(?:[0-9]{5})?[A-Z]*$');
  final keys = <String>{};
  for (final (number, vat) in [(plain(vatId), true), (plain(legalId), false)]) {
    if (number.isEmpty) continue;
    final siren = french.firstMatch(number)?.group(1);
    final withCountry = vat && RegExp('^[A-Z]{2}').hasMatch(number);
    if (siren != null || withCountry) keys.add('vat:$number');
    if (siren != null || !withCountry) keys.add('id:${siren ?? register.firstMatch(number)?.group(1) ?? number}');
  }
  return keys;
}

/// One document the Demo's platform handed over, or somebody uploaded as a PDF.
class DemoDelivery {
  DemoDelivery({
    required this.id,
    required this.arrivedAt,
    this.fileName = '',
    this.kind = DeliveryFileKind.xml,
    this.bytes,
    this.sourceXml,
    this.state = DeliveryState.waiting,
    this.reason,
    this.uploaded = false,
  });

  /// An XML that waits.
  DemoDelivery.xml(String xml, {required this.id, required this.arrivedAt, required this.fileName})
    : kind = DeliveryFileKind.xml,
      bytes = utf8.encode(xml),
      sourceXml = null,
      uploaded = false,
      state = DeliveryState.waiting;

  final String id;
  final DateTime arrivedAt;
  final String fileName;
  final DeliveryFileKind kind;
  final Uint8List? bytes;

  /// The invoice's data of a PDF.
  final String? sourceXml;

  /// Whether a person uploaded it; else the platform handed it over.
  final bool uploaded;
  DeliveryState state;
  DeliveryReason? reason;

  /// The entry of the inbox it is filed under.
  String? inboxId;

  /// The invoice's data the server would keep.
  String get _xml => sourceXml ?? utf8.decode(bytes ?? const []);
}

/// The deliveries of one Demo business, over the inbox they are filed in.
mixin DemoEInvoiceDeliveries implements EInvoiceDeliveryRepository {
  final List<DemoDelivery> deliveries = [];

  /// The business's own VAT number and register number, to tell whether a document is addressed to it.
  ({String vatId, String legalId}) Function() ownNumbers = () => (vatId: '', legalId: '');

  /// The moment an uploaded document arrives at.
  DateTime Function() now = DateTime.now;

  /// The inbox entry of each document's data, and the supplier and number each entry has.
  final Map<String, String> _entryOf = {};
  final List<(Set<String> supplier, String number)> _known = [];

  /// Puts an entry into the inbox and answers its id.
  String addToInbox(InboundEInvoice parsed);

  /// Files the delivery [id] by what its XML says, as the page does with what waits when somebody opens it.
  Future<void> readDelivery(String id) =>
      fileDelivery(id, parseInboundEInvoice(deliveries.singleWhere((d) => d.id == id)._xml));

  /// The one way into the inbox, for an upload and for a delivery: the entry, or why there is none.
  (String?, DeliveryReason?) _take(String xml, InboundEInvoice parsed, {required bool compare}) {
    if (_entryOf[xml] case final entry?) return (entry, DeliveryReason.alreadyHere);
    if (parsed.grossCents != parsed.netCents + parsed.taxCents) return (null, DeliveryReason.totalsDiffer);
    final supplier = _companyKeys(vatId: parsed.supplierVatId);
    final number = parsed.number.replaceAll(RegExp(r'\s'), '').toUpperCase();
    if (compare) {
      if (_ofAnotherCompany(parsed)) return (null, DeliveryReason.otherCompany);
      if (_known.any((k) => k.$2 == number && k.$1.intersection(supplier).isNotEmpty)) {
        return (null, DeliveryReason.alreadyHere);
      }
    }
    _known.add((supplier, number));
    return (_entryOf[xml] = addToInbox(parsed), null);
  }

  /// Whether the buyer named in [parsed] is another company: a number is compared only with one of its own kind.
  bool _ofAnotherCompany(InboundEInvoice parsed) {
    final own = ownNumbers();
    final mine = _companyKeys(vatId: own.vatId, legalId: own.legalId);
    final said = _companyKeys(vatId: parsed.buyerVatId, legalId: parsed.buyerLegalId);
    String kind(String key) => key.split(':').first;
    return said.intersection(mine).isEmpty && said.map(kind).toSet().intersection(mine.map(kind).toSet()).isNotEmpty;
  }

  /// An upload by hand, refused as the server refuses it.
  Future<void> ingest(String workspaceId, String xml, InboundEInvoice parsed) async {
    final (_, refusal) = _take(xml, parsed, compare: false);
    if (refusal == null) return;
    throw PostgrestException(message: 'not taken', code: DkCode.dki16, details: refusal.wire);
  }

  DemoDelivery _at(String id) => deliveries.firstWhere(
    (d) => d.id == id,
    orElse: () => throw const PostgrestException(message: 'unknown document', code: DkCode.dkn01),
  );

  /// How [d] stands, as the server answers.
  DeliveryOutcome _outcome(DemoDelivery d) => (state: d.state, reason: d.reason);

  @override
  Future<List<EInvoiceDelivery>> fetchDeliveries(String workspaceId) async => [
    for (final d in deliveries)
      if (d.state != DeliveryState.filed)
        EInvoiceDelivery(
          id: d.id,
          state: d.state,
          fileName: d.fileName,
          arrivedAt: d.arrivedAt,
          reason: d.reason,
          hasFile: d.bytes != null,
        ),
  ];

  @override
  Future<bool> arrivedByPlatform(String workspaceId, String documentId) async =>
      deliveries.any((d) => !d.uploaded && d.inboxId == documentId);

  /// Takes a PDF by the server's rules: the same bytes are one document, and one without invoice data is unreadable.
  @override
  Future<EInvoiceUploadAnswer> uploadPdf(
    String workspaceId, {
    required String fileName,
    required Uint8List bytes,
  }) async {
    if (!isPdfFile(bytes)) return const EInvoiceUploadRefused(EInvoiceUploadRefusal.notAPdf);
    if (bytes.length > eInvoiceUploadMaxBytes) return const EInvoiceUploadRefused(EInvoiceUploadRefusal.tooLarge);
    for (final d in deliveries) {
      if (d.bytes case final had? when listEquals(had, bytes)) return EInvoiceUploadStored(d.id, _outcome(d));
    }
    final xml = demoInvoiceInPdf(bytes);
    final added = DemoDelivery(
      id: 'demo-upload-${deliveries.length + 1}',
      arrivedAt: now(),
      fileName: fileName,
      kind: DeliveryFileKind.pdf,
      bytes: bytes,
      sourceXml: xml,
      uploaded: true,
      state: xml == null ? DeliveryState.unreadable : DeliveryState.waiting,
      reason: xml == null ? DeliveryReason.noData : null,
    );
    deliveries.insert(0, added);
    return EInvoiceUploadStored(added.id, _outcome(added));
  }

  @override
  Future<EInvoiceDeliveryFile> fetchDeliveryFile(String deliveryId) async {
    final d = _at(deliveryId);
    return EInvoiceDeliveryFile(kind: d.kind, bytes: d.bytes, sourceXml: d.sourceXml);
  }

  @override
  Future<DeliveryOutcome> fileDelivery(String deliveryId, InboundEInvoice parsed, {bool allTheSame = false}) async {
    final d = _at(deliveryId);
    if (d.state != DeliveryState.waiting && !(d.state == DeliveryState.setAside && allTheSame)) return _outcome(d);
    final (entry, refusal) = _take(d._xml, parsed, compare: d.state == DeliveryState.waiting);
    d
      ..inboxId = entry
      ..reason = entry == null ? refusal : null
      ..state = entry != null
          ? DeliveryState.filed
          : refusal == DeliveryReason.totalsDiffer
          ? DeliveryState.unreadable
          : DeliveryState.setAside;
    return _outcome(d);
  }

  @override
  Future<DeliveryOutcome> markDeliveryUnreadable(String deliveryId, DeliveryReason reason) async {
    final d = _at(deliveryId);
    if (d.state == DeliveryState.waiting) {
      d
        ..state = DeliveryState.unreadable
        ..reason = reason;
    }
    return _outcome(d);
  }
}

/// The originals the Demo holds: of the deliveries that brought a file, and the XML of each entry of the inbox that came
/// from one.
mixin DemoEInvoiceOriginals on DemoEInvoiceDeliveries implements EInvoiceOriginalsRepository {
  @override
  Future<List<EInvoiceOriginal>> fetchOriginals(
    String workspaceId, {
    EInvoiceOriginal? after,
    required int limit,
  }) async {
    final all = [
      for (final d in deliveries)
        if (d.bytes != null) EInvoiceOriginal(table: EInvoiceOriginal.deliveries, id: d.id, kind: d.kind),
      for (final id in _entryOf.values)
        EInvoiceOriginal(table: EInvoiceOriginal.inbox, id: id, kind: DeliveryFileKind.xml),
    ]..sort(_inOrder);
    return all.where((o) => after == null || _inOrder(o, after) > 0).take(limit).toList();
  }

  /// The server's order: by table, then by id.
  static int _inOrder(EInvoiceOriginal a, EInvoiceOriginal b) => switch (a.table.compareTo(b.table)) {
    0 => a.id.compareTo(b.id),
    final byTable => byTable,
  };

  @override
  Future<Uint8List?> fetchOriginalBytes(EInvoiceOriginal original) async {
    if (original.table == EInvoiceOriginal.deliveries) return _at(original.id).bytes;
    for (final MapEntry(key: xml, value: id) in _entryOf.entries) {
      if (id == original.id) return utf8.encode(xml);
    }
    throw const PostgrestException(message: 'unknown document', code: DkCode.dkn01);
  }
}
