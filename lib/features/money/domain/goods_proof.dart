// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The papers that prove goods invoiced without VAT left the country: what is recorded, what is enough and what is missing. The
// twin of the server's goods_proof_missing; the rows between the marks of supabase/tests/database/goods_proofs.sql are the table
// both answer to.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// A kind of paper, by the word the server keeps.
enum GoodsProofKind {
  transport('transport'),
  carrierInvoice('carrier_invoice'),
  insurance('insurance'),
  payment('payment'),
  authority('authority'),
  warehouse('warehouse'),
  customerStatement('customer_statement'),
  arrivalConfirmation('arrival_confirmation'),
  exitCertificate('exit_certificate'),
  otherAccepted('other_accepted');

  const GoodsProofKind(this.wire);

  final String wire;

  /// The kind by its [wire] word; null for one this version does not know.
  static GoodsProofKind? of(String wire) => values.where((k) => k.wire == wire).firstOrNull;

  /// Whether the customer writes it: it has no number, and is no paper of an independent party.
  bool get fromCustomer => this == customerStatement || this == arrivalConfirmation;

  /// The kinds that can prove goods that went the way [way]; the confirmation of arrival only where it is [alone] enough.
  static List<GoodsProofKind> forWay(String way, {required bool alone}) => way == 'export'
      ? const [exitCertificate, otherAccepted]
      : [transport, carrierInvoice, insurance, payment, authority, warehouse, customerStatement, if (alone) arrivalConfirmation];
}

/// What still lacks, by the word the server says.
enum GoodsProofGap {
  twoPapers('two_papers'),
  secondPaper('second_paper'),
  customerStatement('customer_statement'),
  exitCertificate('exit_certificate');

  const GoodsProofGap(this.wire);

  final String wire;

  /// The gap by its [wire] word; null for one this version does not know.
  static GoodsProofGap? of(String wire) => values.where((g) => g.wire == wire).firstOrNull;
}

/// What the [papers] still lack for goods that went the way [way] (union, export), sent by [sender]; empty when they are
/// complete. With [alone] the buyer's confirmation of arrival is enough. Issuers are the same without regard to case and blanks.
List<GoodsProofGap> goodsProofMissing({
  required String way,
  required String sender,
  required bool alone,
  required Iterable<({GoodsProofKind kind, String issuer})> papers,
}) {
  final kinds = {for (final p in papers) p.kind};
  if (way == 'export') {
    return kinds.contains(GoodsProofKind.exitCertificate) || kinds.contains(GoodsProofKind.otherAccepted)
        ? const []
        : const [GoodsProofGap.exitCertificate];
  }
  if (alone && kinds.contains(GoodsProofKind.arrivalConfirmation)) return const [];
  final issuers = {
    for (final p in papers)
      if (!p.kind.fromCustomer) p.issuer.replaceAll(RegExp(r'\s'), '').toLowerCase(),
  };
  return [
    if (issuers.isEmpty) GoodsProofGap.twoPapers else if (issuers.length == 1) GoodsProofGap.secondPaper,
    if ((sender == 'customer' || sender == 'carrier_customer') && !kinds.contains(GoodsProofKind.customerStatement))
      GoodsProofGap.customerStatement,
  ];
}

/// The day the papers of goods delivered on [delivered] are looked for: inside the Union the 10th of the month after it. For an
/// export no time limit is known, so it is the day of the delivery.
DateTime goodsProofDay(String way, DateTime delivered) =>
    way == 'union' ? DateTime.utc(delivered.year, delivered.month + 1, 10) : delivered;

/// One way goods without VAT of an invoice went, with what its papers lack.
class GoodsProofWay {
  const GoodsProofWay({
    required this.kind,
    required this.from,
    required this.to,
    required this.sender,
    required this.deliveredOn,
    required this.day,
    required this.due,
    required this.kinds,
    required this.missing,
  });

  /// Reads one row of `ways`. A gap this version does not know still counts: [unknownGap] says so.
  factory GoodsProofWay.fromJson(JsonReader r) => GoodsProofWay(
    kind: r.stringOr('kind'),
    from: r.stringOr('from'),
    to: r.stringOr('to'),
    sender: r.stringOr('sender'),
    deliveredOn: r.dateTimeOrNull('delivered_on'),
    day: r.dateTimeOrNull('day'),
    due: r.isTrue('due'),
    kinds: [for (final k in r.strings('kinds')) ?GoodsProofKind.of(k)],
    missing: [for (final g in r.strings('missing')) GoodsProofGap.of(g)],
  );

  /// union or export.
  final String kind;
  final String from, to, sender;
  final DateTime? deliveredOn;

  /// The day shown: the last one for the papers while [due], else the day of the delivery.
  final DateTime? day;

  /// Whether [day] is a time limit.
  final bool due;

  /// The papers that can prove this way.
  final List<GoodsProofKind> kinds;

  /// What lacks; null stands for a gap this version does not know.
  final List<GoodsProofGap?> missing;

  /// Whether the goods left the Union.
  bool get isExport => kind == 'export';

  /// Whether something lacks that this version has no word for.
  bool get unknownGap => missing.contains(null);
}

/// A recorded paper; a withdrawn one stays readable with its reason.
class GoodsProofRecord {
  const GoodsProofRecord({
    required this.id,
    required this.to,
    required this.kind,
    required this.issuer,
    required this.reference,
    required this.paperOn,
    required this.note,
    required this.by,
    required this.on,
    this.withdrawnBy = '',
    this.withdrawnOn,
    this.withdrawnReason = '',
  });

  /// Reads one row of `records`.
  factory GoodsProofRecord.fromJson(JsonReader r) => GoodsProofRecord(
    id: r.string('id'),
    to: r.stringOr('to'),
    kind: GoodsProofKind.of(r.stringOr('kind')),
    issuer: r.stringOr('issuer'),
    reference: r.stringOr('reference'),
    paperOn: r.dateTimeOrNull('paper_on'),
    note: r.stringOr('note'),
    by: r.stringOr('by'),
    on: r.dateTimeOrNull('on'),
    withdrawnBy: r.stringOr('withdrawn_by'),
    withdrawnOn: r.dateTimeOrNull('withdrawn_on'),
    withdrawnReason: r.stringOr('withdrawn_reason'),
  );

  final String id, to;
  final GoodsProofKind? kind;
  final String issuer, reference, note, by, withdrawnBy, withdrawnReason;
  final DateTime? paperOn, on, withdrawnOn;

  bool get withdrawn => withdrawnOn != null;

  /// This paper, withdrawn by [by] on [on] because of [reason].
  GoodsProofRecord withdrawnFor(String reason, {required String by, required DateTime on}) => GoodsProofRecord(
    id: id, to: to, kind: kind, issuer: issuer, reference: reference, paperOn: paperOn, note: note, by: this.by, on: this.on,
    withdrawnBy: by, withdrawnOn: on, withdrawnReason: reason,
  );
}

/// The proofs of one invoice: whether it still asks for them, each way its goods went and each paper.
class InvoiceGoodsProofs {
  const InvoiceGoodsProofs({required this.may, required this.asks, required this.ways, required this.records});

  /// Reads the answer of `invoice_goods_proofs_v1`.
  factory InvoiceGoodsProofs.of(Object? raw) {
    final r = JsonReader.of(raw, context: 'goods proofs');
    return InvoiceGoodsProofs(
      may: r.isTrue('may'),
      asks: r.isTrue('asks'),
      ways: r.objects('ways', GoodsProofWay.fromJson),
      records: r.objects('records', GoodsProofRecord.fromJson),
    );
  }

  /// Whether who asks may record and withdraw.
  final bool may;

  /// False for a cancelled or fully credited invoice.
  final bool asks;
  final List<GoodsProofWay> ways;
  final List<GoodsProofRecord> records;
}

/// An invoice whose proofs lack something, with the day that is shown for it.
typedef InvoiceProofsWaiting = ({String invoiceId, String number, String customer, DateTime? day, bool due});

/// A paper as a person writes it down; [to] is null while the goods of the invoice went to one country only.
typedef GoodsProofEntry = ({String? to, GoodsProofKind kind, String issuer, String reference, DateTime paperOn, String note});

/// How many characters the server keeps of a paper: of its issuer, of its number, and of a note or a reason.
abstract final class GoodsProofLimits {
  static const issuer = 200;
  static const reference = 100;
  static const text = 500;
}

/// Reads, records and withdraws the proofs of invoices.
abstract interface class GoodsProofsRepository {
  /// The proofs of the invoice [invoiceId].
  Future<InvoiceGoodsProofs> ofInvoice(String workspaceId, String invoiceId);

  /// Keeps the paper [entry] with the invoice [invoiceId]; the proofs as they then stand.
  Future<InvoiceGoodsProofs> record(String workspaceId, String invoiceId, GoodsProofEntry entry);

  /// Withdraws the paper [proofId] because of [reason]; the proofs as they then stand.
  Future<InvoiceGoodsProofs> withdraw(String workspaceId, String proofId, String reason);

  /// The invoices whose proofs lack something, the earliest day first.
  Future<List<InvoiceProofsWaiting>> missing(String workspaceId);
}
