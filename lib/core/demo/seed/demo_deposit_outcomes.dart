// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What becomes of a paid deposit of the Demo's appointments, as the server decides it (1196, 1238). The appointment
// took place (the person attended and it has ended): the price frozen at booking less the deposit is invoiced as one
// line of the service, naming the deposit invoice, so the deposit and the remainder add up to the price. Cancelled
// after the free cancellation, or not attended: the deposit is treated as the business chose in its settings: kept as
// invoiced; or credited in full and replaced by a cancellation indemnity outside the scope of VAT; or returned by a
// credit note, as it is while nothing is chosen. Cancelled in time: returned by a credit note. Either way a cancelled
// appointment gives its time back. Said once per deposit, when the appointments are next read.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show
        CommercialAmounts,
        CommercialLineV1,
        CommercialUnitPrice,
        Invoice,
        InvoiceVatTotal,
        creditableLines,
        parseCommercialDecimal;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show minorToText;

import '../../documents/deposit_wording.dart';
import '../../settings/setting_defaults.g.dart';
import '../data/demo_money.dart';
import '../data/demo_sessions.dart' show DemoSessionBooking;
import '../data/money/standalone/demo_standalone_domain.dart';
import '../demo_clock.dart' show demoDateOf;
import '../demo_setting_seed.dart';

/// What a service asks as a deposit: its price, its own share (null: the business's), its name and VAT rate.
typedef DepositAsked = ({String id, String name, int price, int? percent, String? vatRateId});

/// A deposit invoiced for an appointment: whose booking in which session, its invoice and number, its amount, and the
/// service as it was asked at booking (its price is the frozen one the remainder is reckoned from).
typedef DemoDeposit = ({String workspaceId, String sessionId, String bookingId, String memberId, String invoiceId,
    String number, int amount, DepositAsked service});

/// What became of a paid deposit: `applied` (the remainder invoiced, [remainderInvoiceId] null when nothing was left),
/// `kept_invoiced`, `indemnity` ([creditNoteId] the credit note of the deposit invoice, [indemnityInvoiceId] the
/// cancellation indemnity issued in its place), or `returned` ([creditNoteId] the credit note of the deposit invoice).
typedef DemoDepositOutcome = ({String treatment, String? remainderInvoiceId, String? creditNoteId,
    String? indemnityInvoiceId});

/// The setting that holds the owner's choice of treatment for a kept deposit ('' : not chosen yet).
const demoKeptDepositKey = 'sessions.kept_deposit_treatment';

/// The treatment the Demo's business [workspaceId] starts with for a kept deposit: its seeded setting, else the
/// registry's default (none chosen). The app's settings replace it once wired ([DemoDepositOutcomes.keptTreatment]).
Future<String> _seededKeptTreatment(String workspaceId) async =>
    demoSettingSeed
        .where((s) => s.workspaceId == workspaceId && s.key == demoKeptDepositKey)
        .map((s) => '${s.value}')
        .lastOrNull ??
    SettingDefaults.sessionsKeptDepositTreatment;

/// The paid deposits of the Demo's appointments and what became of each; [DemoAppointmentDeposits] hands each one
/// over once it is paid and asks [follow] whenever the appointments are read.
class DemoDepositOutcomes {
  /// Over [_money]'s invoices and [_book]'s bookings; [freed] gives a cancelled appointment's session time back.
  DemoDepositOutcomes(this._money, this._book, {required this.freed});

  final DemoMoney _money;
  final DemoSessionBooking _book;

  /// Called with the session of an appointment that was cancelled, so its time is offered again.
  final void Function(String sessionId) freed;

  /// The owner's treatment of a kept deposit for a business ('' : none chosen); the Demo's seeded value until the
  /// scope wires the app's settings in, so that a choice made on the services page applies at once.
  Future<String> Function(String workspaceId) keptTreatment = _seededKeptTreatment;

  final List<DemoDeposit> _paid = [];
  final Map<String, DemoDepositOutcome> _outcomes = {};

  /// What the deposit of [bookingId] came to; null when none is paid, or its outcome is known already.
  int? paidAmountOf(String bookingId) => _paid.where((d) => d.bookingId == bookingId).firstOrNull?.amount;

  /// Whether the deposit of [bookingId] collects its price on its own way: paid and not decided, applied or kept. One that
  /// was given back collects nothing.
  bool collects(String bookingId) => switch (outcomeOf(bookingId)) {
    final outcome? => outcome.treatment != 'returned',
    null => _paid.any((d) => d.bookingId == bookingId),
  };

  /// What became of the deposit of [bookingId], or null while its appointment is still ahead (or it was never paid).
  DemoDepositOutcome? outcomeOf(String bookingId) => _outcomes[bookingId];

  /// Takes [deposit] in once it is paid in full.
  void paid(DemoDeposit deposit) => _paid.add(deposit);

  /// The paid deposit of [bookingId], moved with its appointment to [sessionId] and [newBookingId]; false when none is
  /// paid for it.
  bool moved(String bookingId, {required String sessionId, required String newBookingId}) {
    final d = _paid.where((d) => d.bookingId == bookingId).firstOrNull;
    if (d == null) return false;
    _paid
      ..remove(d)
      ..add((workspaceId: d.workspaceId, sessionId: sessionId, bookingId: newBookingId, memberId: d.memberId,
          invoiceId: d.invoiceId, number: d.number, amount: d.amount, service: d.service));
    return true;
  }

  /// Concludes each paid deposit whose appointment took place, was cancelled or was missed; the others wait.
  Future<void> follow() async {
    for (final d in [..._paid]) {
      final booking = (await _book.bookingsOf(d.workspaceId, d.memberId)).where((b) => b.id == d.bookingId).firstOrNull;
      final item = _book.mineOf(d.memberId, workspaceId: d.workspaceId, workspaceName: '')
          .where((i) => i.id == d.bookingId)
          .firstOrNull;
      if (booking == null || item == null) continue;
      final ended = !_money.clock().isBefore(item.endsAt);
      final DemoDepositOutcome outcome;
      // by the booking's wire state, as the server's triggers read it
      switch (booking.state.wire) {
        case 'attended' when ended:
          outcome = (treatment: 'applied', remainderInvoiceId: await _remainder(d, item.startsAt), creditNoteId: null,
              indemnityInvoiceId: null);
        case 'no_show' when ended:
          outcome = await _conclude(d, kept: SettingDefaults.sessionsNoShowCost != 'nothing');
        case 'cancelled':
          // only the person cancels an appointment in the Demo; a business's cancellation is never late
          outcome = await _conclude(d,
              kept: booking.cancelledLate && SettingDefaults.sessionsLateCancelCost != 'nothing');
          freed(d.sessionId);
        default:
          continue;
      }
      _paid.remove(d);
      _outcomes[d.bookingId] = outcome;
    }
  }

  /// The deposit [d] of an appointment that did not take place: kept by the owner's treatment where [kept] (as
  /// invoiced, or credited and replaced by a cancellation indemnity), else returned by a credit note of the whole
  /// deposit invoice.
  Future<DemoDepositOutcome> _conclude(DemoDeposit d, {required bool kept}) async {
    final chosen = kept ? await keptTreatment(d.workspaceId) : '';
    // a Demo business without a rate outside the scope of VAT (only the French ones have it) cannot issue the
    // indemnity: the deposit stays with it as invoiced, which is what the person pays either way
    final outside = _money.vatRates.any((r) => r.active && r.category == 'O' && !r.outsideBase);
    if (chosen == 'kept_invoiced' || (chosen == 'indemnity' && !outside)) {
      return (treatment: 'kept_invoiced', remainderInvoiceId: null, creditNoteId: null, indemnityInvoiceId: null);
    }
    final credit = await _creditWhole(d);
    if (chosen == 'indemnity') {
      return (treatment: 'indemnity', remainderInvoiceId: null, creditNoteId: credit,
          indemnityInvoiceId: _indemnity(d));
    }
    return (treatment: 'returned', remainderInvoiceId: null, creditNoteId: credit, indemnityInvoiceId: null);
  }

  /// The credit note of the whole deposit invoice of [d], once under the deposit's request; null when the invoice is
  /// not found.
  Future<String?> _creditWhole(DemoDeposit d) async {
    final invoice = _money.invoices.where((i) => i.id == d.invoiceId).firstOrNull;
    final credit = invoice == null
        ? null
        : await _money.standaloneInvoiceCommands.issueCreditNote(
            workspaceId: d.workspaceId,
            invoiceId: d.invoiceId,
            requestId: 'deposit-conclude-${d.bookingId}',
            lines: [
              for (final c in creditableLines(invoice, _money.invoices)) (lineId: c.lineId, quantity: c.left.text),
            ],
          );
    return credit?.invoiceId;
  }

  /// The cancellation indemnity kept in place of [d]'s deposit, as the server issues it (session_deposit_indemnity_issue):
  /// the deposit invoice's line, renamed, at the deposit's amount, outside the scope of VAT (0 %, category O) with the
  /// reason in the language of the paper, for the deposit invoice's person and parties, numbered from the invoice series
  /// and due today. Answers its id; null when the deposit invoice is not found.
  String? _indemnity(DemoDeposit d) {
    final deposit = _money.invoices.where((i) => i.id == d.invoiceId).firstOrNull;
    if (deposit == null || deposit.lines.isEmpty) return null;
    final language = _money.standaloneInvoiceCommands.deposits.languageOf(d.workspaceId, d.memberId);
    final line = deposit.lines.first;
    final facts = line.commercial is CommercialLineV1 ? line.commercial! as CommercialLineV1 : null;
    final Invoice indemnity = deposit.copyWith(
      id: 'inv-${_money.nextInvoiceId++}',
      number: demoDrawNumber(_money, 'invoice'),
      issuedAt: _money.clock(),
      lines: [
        line.copyWith(
          label: indemnityLineLabel(d.service.name, language: language),
          amountCents: d.amount,
          vatPercent: 0,
          vatCategory: 'O',
          // the deposit's frozen wording would print over the new label
          text: null,
          commercial: facts == null
              ? null
              : CommercialLineV1(
                  lineId: 'indemnity-${d.bookingId}',
                  quantity: facts.quantity,
                  unit: facts.unit,
                  unitPrice: CommercialUnitPrice(
                    amount: parseCommercialDecimal(minorToText(d.amount, deposit.currency)).value!,
                    currency: facts.unitPrice.currency,
                    gross: true,
                    baseQuantity: facts.unitPrice.baseQuantity,
                  ),
                  supply: facts.supply,
                  amounts: CommercialAmounts(currency: facts.amounts.currency, netMinor: d.amount, taxMinor: 0,
                      grossMinor: d.amount, rule: facts.amounts.rule),
                  source: facts.source,
                  itemId: facts.itemId,
                  variantId: facts.variantId,
                  dimensions: facts.dimensions,
                  taxFacts: {...facts.taxFacts, 'category': 'O', 'vat_percent': 0},
                  discount: facts.discount,
                ),
        ),
      ],
      totalCents: d.amount,
      vatTotals: [
        InvoiceVatTotal(percent: 0, category: 'O', grossCents: d.amount, netCents: d.amount, vatCents: 0,
            exemptionReason: indemnityVatReason(language: language)),
      ],
      lineTracks: const {},
      creditOfInvoiceId: null,
      dueOn: demoDateOf(_money.clock()),
    );
    _money.invoices.insert(0, indemnity);
    return indemnity.id;
  }

  /// The remainder of [d]'s appointment, held on [startsAt]: the frozen price less the deposit, one line of the
  /// service at its VAT rate naming the deposit invoice, in the language of the paper and the business's currency; null when the
  /// deposit was the whole price.
  Future<String?> _remainder(DemoDeposit d, DateTime startsAt) async {
    final left = d.service.price - d.amount;
    if (left <= 0) return null;
    final commands = _money.standaloneInvoiceCommands;
    final today = demoDateOf(_money.clock());
    final day = demoDateOf(startsAt);
    final saved = await commands.saveDraft(
      workspaceId: d.workspaceId,
      draft: StandaloneDraft(subjectMemberId: d.memberId, serviceDate: day.isBefore(today) ? day : today, dueOn: today,
          lines: [
            StandaloneLine(
              description: remainderLineLabel(d.service.name, d.number,
                  language: commands.deposits.languageOf(d.workspaceId, d.memberId)),
              quantity: '1',
              unitCode: lineUnitPiece,
              unitLabel: 'pc',
              unEceCode: 'H87',
              unitPrice: minorToText(left, commands.currency),
              grossPrice: true,
              serviceId: d.service.id,
              vatRateId: d.service.vatRateId,
            ),
          ]),
    );
    final issued = await commands.issue(workspaceId: d.workspaceId, draftId: saved.draftId, revision: saved.revision,
        requestId: 'deposit-remainder-${d.bookingId}');
    return issued.invoiceId;
  }
}
