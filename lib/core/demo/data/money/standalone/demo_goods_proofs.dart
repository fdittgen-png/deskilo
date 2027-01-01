// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's papers for goods invoiced without VAT, kept beside its invoices by the rules of the server: only added to, withdrawn
// with a reason, and never a change of the invoice.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show compareDocumentNumbers;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show IssuingGateValue, TaxDomain, TaxReferenceQueries;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../codes/dk_code.dart';
import '../../../demo_table.dart';
import '../../../demo_workspace_context.dart' show demoTaxReference;
import '../../demo_feature_gate.dart' show demoFeatureRefusal;
import '../../demo_orders_domain.dart';
import '../../demo_workspace_domain.dart' show WorkspaceFeature, WorkspacePermission, effectivePermissions;
import '../../workspace_repository.dart';

/// The proofs of the invoices of one Demo space.
class DemoGoodsProofs implements GoodsProofsRepository {
  DemoGoodsProofs(this._business, this._clock, this._invoices);

  final FakeWorkspaceRepository? Function() _business;
  final DateTime Function() _clock;
  final Iterable<Invoice> Function() _invoices;

  /// The recorded papers with the invoice each belongs to, the oldest first.
  final _kept = DemoTable<({String invoiceId, GoodsProofRecord paper})>((k) => k.paper.id);

  /// Lays down the [paper] of the invoice [invoiceId], as it was recorded before the visit.
  void seed(String invoiceId, GoodsProofRecord paper) => _kept.add((invoiceId: invoiceId, paper: paper));

  Never _refuse(String detail) =>
      throw PostgrestException(message: 'goods proof: $detail', code: DkCode.dkq25, details: detail);

  /// Whether the visitor holds one of the [rights] in the business [workspaceId]; the widget tests have no business.
  bool _holds(String workspaceId, List<WorkspacePermission> rights) {
    final business = _business();
    if (business == null) return true;
    final space = business.target(workspaceId);
    return space != null && rights.any(effectivePermissions(business.myMember, space).contains);
  }

  /// Refuses somebody who has none of the [rights], and with [writes] a business that does not invoice.
  void _require(String workspaceId, List<WorkspacePermission> rights, {bool writes = false}) {
    if (!_holds(workspaceId, rights)) {
      throw const PostgrestException(message: 'you may not do this', code: DkCode.dkn01);
    }
    final business = _business();
    final off = writes && business != null
        ? demoFeatureRefusal(business, WorkspaceFeature.invoicing, workspaceId: workspaceId)
        : null;
    if (off != null) throw off;
  }

  /// The invoice [invoiceId], or the refusal of one that is not there.
  Invoice _invoice(String workspaceId, String invoiceId) =>
      _invoices().where((i) => i.id == invoiceId && i.workspaceId == workspaceId).firstOrNull ??
      (throw const PostgrestException(message: 'unknown invoice', code: DkCode.dkb02));

  /// Whether [invoice] still asks for proofs: no credit note, not cancelled and not credited in full.
  bool _asks(Invoice invoice) {
    final credited = _invoices()
        .where((n) => n.workspaceId == invoice.workspaceId && n.creditOfInvoiceId == invoice.id && !n.isVoided)
        .fold(0, (sum, n) => sum - n.totalCents);
    return !invoice.isVoided && invoice.creditOfInvoiceId == null && !(credited > 0 && credited >= invoice.totalCents);
  }

  /// What the line [line] froze of its goods without VAT; null for any other line.
  Map<String, Object?>? _mark(InvoiceLine line) {
    final facts = switch (line.commercial) {
      final CommercialLineV1 v1 => v1.taxFacts,
      final CommercialLineUnsupported u => u.raw['tax_facts'],
      null => null,
    };
    final mark = facts is Map ? facts['free_of_vat'] : null;
    return mark is Map ? mark.cast<String, Object?>() : null;
  }

  /// Whether a seller in [country] needs no other paper than the confirmation of arrival, on the day [on].
  bool _alone(String country, DateTime on) => demoTaxReference()
      .ownRows(TaxDomain.issuingGate, country, asOf: '$on'.substring(0, 10))
      .any((r) => r.key == 'goods_arrival_confirmation' && switch (r.value) {
        final IssuingGateValue gate => gate.supported,
        _ => false,
      });

  /// Each country the goods without VAT of [invoice] went to, with what its papers lack.
  List<GoodsProofWay> _ways(Invoice invoice) {
    final marks = <String, Map<String, Object?>>{};
    for (final line in invoice.lines) {
      final mark = _mark(line);
      if (mark != null) marks.putIfAbsent('${mark['to']}', () => mark);
    }
    return [
      for (final MapEntry(key: to, value: mark) in (marks.entries.toList()..sort((a, b) => a.key.compareTo(b.key))))
        if ((mark: mark, on: DateTime.parse('${mark['delivered_on']}'.substring(0, 10))) case (:final mark, :final on))
          _way(invoice, to, mark, on, alone: _alone('${mark['from']}', on)),
    ];
  }

  /// The way to [to] of [invoice], delivered on [on].
  GoodsProofWay _way(Invoice invoice, String to, Map<String, Object?> mark, DateTime on, {required bool alone}) {
    final kind = '${mark['kind']}', sender = '${mark['sender'] ?? ''}';
    return GoodsProofWay(
      kind: kind,
      from: '${mark['from']}',
      to: to,
      sender: sender,
      deliveredOn: on,
      day: goodsProofDay(kind, on),
      due: kind == 'union',
      kinds: GoodsProofKind.forWay(kind, alone: alone),
      missing: goodsProofMissing(way: kind, sender: sender, alone: alone, papers: [
        for (final (:invoiceId, :paper) in _kept)
          if (invoiceId == invoice.id && paper.to == to && !paper.withdrawn) (kind: paper.kind!, issuer: paper.issuer),
      ]),
    );
  }

  /// The answer of invoice_goods_proofs_v1.
  InvoiceGoodsProofs _answer(Invoice invoice) => InvoiceGoodsProofs(
    may: _holds(invoice.workspaceId, const [WorkspacePermission.issueInvoices]),
    asks: _asks(invoice),
    ways: _ways(invoice),
    records: [for (final k in _kept) if (k.invoiceId == invoice.id) k.paper],
  );

  /// The name of who acts, and the day.
  (String, DateTime) _who() {
    final now = _clock(), business = _business();
    return (business?.nameOf(business.myMember.id) ?? '', DateTime(now.year, now.month, now.day));
  }

  @override
  Future<InvoiceGoodsProofs> ofInvoice(String workspaceId, String invoiceId) async {
    _require(workspaceId, const [WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances]);
    return _answer(_invoice(workspaceId, invoiceId));
  }

  @override
  Future<InvoiceGoodsProofs> record(String workspaceId, String invoiceId, GoodsProofEntry entry) async {
    _require(workspaceId, const [WorkspacePermission.issueInvoices], writes: true);
    final invoice = _invoice(workspaceId, invoiceId);
    if (!_asks(invoice)) _refuse('closed');
    final ways = _ways(invoice);
    final way = ways.where((w) => w.to == entry.to || (entry.to == null && ways.length == 1)).firstOrNull;
    final issuer = entry.issuer.trim(), reference = entry.reference.trim(), note = entry.note.trim();
    final (by, today) = _who();
    if (way == null) _refuse('way');
    if (!way.kinds.contains(entry.kind)) _refuse('kind');
    if (issuer.length < 2 || issuer.length > 200) _refuse('issuer');
    if (reference.length > 100 || (reference.isEmpty && !entry.kind.fromCustomer)) _refuse('reference');
    if (entry.paperOn.isAfter(today)) _refuse('day');
    if (note.length > 500) _refuse('note');
    final said = (way.to, entry.kind, issuer, reference, entry.paperOn, note);
    final papers = [for (final k in _kept) if (k.invoiceId == invoiceId && !k.paper.withdrawn) k.paper];
    if (!papers.any((p) => (p.to, p.kind, p.issuer, p.reference, p.paperOn, p.note) == said)) {
      _kept.add((
        invoiceId: invoiceId,
        paper: GoodsProofRecord(
          id: _kept.nextId('proof'), to: way.to, kind: entry.kind, issuer: issuer, reference: reference,
          paperOn: entry.paperOn, note: note, by: by, on: today,
        ),
      ));
    }
    return _answer(invoice);
  }

  @override
  Future<InvoiceGoodsProofs> withdraw(String workspaceId, String proofId, String reason) async {
    _require(workspaceId, const [WorkspacePermission.issueInvoices], writes: true);
    final why = reason.trim();
    if (why.length < 3 || why.length > 500) _refuse('reason');
    final kept = _kept.byId(proofId);
    if (kept == null) _refuse('unknown');
    final (:invoiceId, :paper) = kept;
    if (!paper.withdrawn) {
      final (by, today) = _who();
      _kept.upsert((invoiceId: invoiceId, paper: paper.withdrawnFor(why, by: by, on: today)));
    }
    return _answer(_invoice(workspaceId, invoiceId));
  }

  /// The way of [invoice] that lacks something and has the earliest day; null when its papers are complete.
  GoodsProofWay? _earliestOpen(Invoice invoice) {
    final open = _ways(invoice).where((w) => w.missing.isNotEmpty).toList()..sort((a, b) => a.day!.compareTo(b.day!));
    return open.firstOrNull;
  }

  @override
  Future<List<InvoiceProofsWaiting>> missing(String workspaceId) async {
    _require(workspaceId, const [WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances]);
    final waiting = <InvoiceProofsWaiting>[
      for (final i in _invoices())
        if (i.workspaceId == workspaceId && _asks(i))
          if (_earliestOpen(i) case final w?)
            (invoiceId: i.id, number: i.number, customer: i.memberName, day: w.day, due: w.due),
    ];
    return waiting..sort((a, b) {
      final byDay = a.day!.compareTo(b.day!);
      return byDay != 0 ? byDay : compareDocumentNumbers(a.number, b.number);
    });
  }
}
