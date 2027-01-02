// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4165 / #4718 -- the state of the Demo's standalone invoice commands over one space's money store: the drafts and
// what each became, the invoices issued with their goods on deliveries, and the settings the space wires (the goods
// ledger, the delivery switch, the business and its named terms). The units read it; the commands extend it.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../../codes/dk_code.dart';
import '../../../demo_workspace_context.dart' show demoTaxReference;
import '../../demo_money.dart';
import '../../demo_rental_charges.dart';
import '../../workspace_repository.dart';
import '../demo_deliveries_domain.dart' show CreditGoodsAnswers, GoodsAnswers;
import '../demo_document_language.dart';
import '../demo_frozen_terms.dart';
import 'demo_charge_facts.dart';
import 'demo_deposit_book.dart';
import 'demo_goods_abroad.dart';
import 'demo_goods_proofs.dart';
import 'demo_invoice_goods.dart';
import 'demo_line_tax.dart';
import 'demo_rental_lines.dart';
import 'demo_standalone_domain.dart';
import 'demo_standalone_rules.dart';

/// A draft as the Demo keeps it: the draft at its revision, and the invoice it became.
typedef DemoStandaloneDraft = ({
  StandaloneDraft draft,
  int revision,
  String? invoiceId,
});

class DemoStandaloneBook {
  DemoStandaloneBook(this.money);

  /// The space's one in-memory money store.
  final DemoMoney money;

  /// The goods ledger the invoices sell from; none refuses a goods line as the server does with the ledger off.
  DemoInvoiceGoods? goods;

  /// The charges of the space's rentals, which a draft line may bill; none refuses such a line as an unknown rental. Null
  /// while the space has rented nothing out.
  DemoRentalCharges? Function()? rentals;

  /// #4561 -- goods leave on deliveries of their own (goodsDelivery on): the issue takes nothing out of the store.
  bool Function() goodsOnDelivery = _never;
  static bool _never() => false;

  /// #4561 -- what the deliveries of an invoice took out of a line, when goods leave on deliveries: a credit gives
  /// back no more than that, as the server bounds it.
  ExactQuantity Function(String invoiceId, String lineId)? deliveredOf;

  /// Checks the answers about the goods of an invoice to cancel and gives back what moves them; unset, no goods are followed.
  Future<Future<void> Function()> Function(String invoiceId, GoodsAnswers? answers) goodsAtVoid = (_, _) async => () async {};

  /// The same for a credit note to cancel, whose goods lie here.
  Future<Future<void> Function()> Function(String creditId, CreditGoodsAnswers? answers) creditGoodsAtVoid =
      (_, _) async => () async {};

  /// What brings the goods of a draft to the store when it invoices goods again that a cancelled invoice left with the
  /// customer; null for any other draft.
  Future<void> Function()? Function(String draftId) goodsAgain = (_) => null;

  /// The invoices issued with their goods on deliveries: only theirs are bounded by what was delivered.
  final Set<String> onDelivery = {};
  final Map<String, DemoStandaloneDraft> drafts = {};
  var _next = 1;

  /// The business's currency, as the demo's invoices are issued in.
  String currency = 'EUR';

  /// #4566 -- the business that issues: what a document's frozen language is read from (null: none is frozen).
  FakeWorkspaceRepository? business;
  DemoNamedTerms? namedTerms; // #4715: a draft's named profile, frozen before the invoice takes its number

  /// #4855 -- the category each line takes from the business and its buyer, the switch for EU businesses read.
  late final DemoLineTax tax = DemoLineTax(() => business);

  /// What is said of goods that cross a border, on the quotes, the orders and the invoices of the space.
  late final DemoGoodsAbroad abroad = DemoGoodsAbroad(() => business, money.clock);

  /// The papers that prove the goods the space invoiced without VAT.
  late final DemoGoodsProofs proofs = DemoGoodsProofs(() => business, money.clock, () => money.invoices);

  /// The deposits asked on the space's quotes, and what a final invoice takes off for them.
  late final DemoDepositBook deposits = DemoDepositBook(this);

  /// The id a new draft takes.
  String nextDraftId() => 'demo-draft-${_next++}';

  /// The day the Demo's money stands on.
  DateTime get today {
    final now = money.clock();
    return DateTime(now.year, now.month, now.day);
  }

  /// The language and format locale 0753 freezes on a document [workspaceId] issues to [memberId] now.
  ({String language, String formatLocale})? frozenLocale(
    String workspaceId,
    String memberId,
  ) => switch (business) {
    final b? => demoFrozenDocumentLocale(
      b,
      demoTaxReference(),
      workspaceId: workspaceId,
      memberId: memberId,
      day: money.clock(),
    ),
    null => null,
  };

  /// The legal facts an invoice [workspaceId] issues to [memberId] now freezes, with the [terms] its draft names.
  Map<String, Object?>? frozenFacts(String workspaceId, String memberId, {Map<String, Object?>? terms}) =>
      demoFrozenFacts(
        business,
        workspaceId,
        memberId: memberId,
        today: today,
        customer: tax.customerOf?.call(workspaceId, memberId),
        terms: terms,
      );

  PostgrestException refused(String detail) => PostgrestException(
    message: 'invoice_essentials_missing',
    code: DkCode.dki01,
    details: detail,
  );

  /// The draft [draftId] of [workspaceId] priced as the server prices it, or the facts it lacks.
  ({Map<String, Object?>? preview, List<String> missing}) build(
    String workspaceId,
    String draftId,
  ) {
    final d = drafts[draftId]!.draft;
    final sent = abroad.ofDraft(workspaceId, draftId, d.subjectMemberId, d.lines);
    final missing = <String>[
      // what the business itself lacks stops every document alike
      ...money.invoiceMissing.where((key) => key.startsWith('seller_')),
      if (d.lines.isEmpty) 'lines',
      if (d.dueOn.isBefore(today)) 'due_on_before_issue',
      ...DemoGoodsAbroad.missing(sent),
    ];
    // the charges are read again: a rental may have been invoiced or cancelled since the draft was saved
    final rental = demoRentalLines(rentals?.call(), d.subjectMemberId, d.lines);
    missing.addAll(rental.missing);
    final lines = <Map<String, Object?>>[];
    final untaxed = tax.untaxedCategory(workspaceId);
    for (final (i, l) in rental.lines.indexed) {
      // a charge recorded with VAT keeps its rate, and no invoice of a business that charges none can carry it
      if (rental.rates[l.reservationChargeId] case final charged? when untaxed.isNotEmpty && charged > 0) {
        if (!missing.contains('vat_charged_not_registered')) missing.add('vat_charged_not_registered');
        missing.add('line_${i + 1}_vat_charged:${'$charged'.replaceFirst(RegExp(r'\.0$'), '')}');
        continue;
      }
      final rate = money.vatRates.where((r) => r.id == l.vatRateId).firstOrNull;
      final judged = tax.taxOf(workspaceId, d.subjectMemberId, l);
      if (judged.ask case final ask?) {
        missing.add('line_${i + 1}_${ask.wire}');
        continue;
      }
      final kind = DemoGoodsAbroad.categoryOf(sent, l, rental.lines, judged.vat.category);
      final category = kind == '' ? untaxed : kind;
      if (category == null) {
        missing.add('line_${i + 1}_goods_charge');
        continue;
      }
      final built = demoStandaloneLine(
        i + 1,
        l,
        rental.rates[l.reservationChargeId] ?? rate?.percent ?? money.defaultVatPercent,
        currency: currency,
        goods: goods,
        vat: (category: category, place: judged.vat.place),
      );
      missing.addAll(built.missing);
      if (built.line case final line?) {
        lines.add(demoWithCharge(abroad.marked(line, l, rental.lines, sent, d.serviceDate), l, rental.lines));
      }
    }
    final sold = missing.isEmpty && !goodsOnDelivery()
        ? demoSoldLines(d.lines, goods)
        : const <DemoSoldLine>[];
    if (sold.isNotEmpty) {
      final short = goods!.shortLine([
        for (final s in sold) (itemId: s.itemId, quantity: s.quantity),
      ]);
      if (short != null) {
        // a short component is named behind the fact, as the server names it
        final name = short.component?.hint;
        missing.add('line_${sold[short.line].n}_stock_not_enough${name == null ? '' : ':$name'}');
      }
    }
    // as the server: the paid deposit of the quote behind this invoice, below zero after the draft's own lines
    final off = deposits.deduction(workspaceId, draftId, missing.isEmpty ? lines : null);
    missing.addAll(off.missing);
    if (missing.isNotEmpty) return (preview: null, missing: missing);
    return (
      missing: const [],
      preview: demoStandalonePreview(
        [...deposits.marked(draftId, demoChargesSettled(lines, off.lines)), ...off.lines],
        currency,
      ),
    );
  }
}
