// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/bank/bank_file.dart';
import '../../../features/money/domain/bank/bank_match.dart';
import '../../../features/money/domain/bank/bank_statement.dart';
import '../../codes/dk_code.dart';
import '../../settings/setting_defaults.g.dart';
import 'bank_line_ends.dart';
import 'bank_reconciliation_fixture.dart';
import 'bank_statement_repository.dart';
import 'bank_unmatch_in.dart' show demoRequireIssueRight;
import 'demo_bank_domain.dart';
import 'demo_money.dart';
import 'demo_till_card_weekend.dart' show demoCardPayout;

// #5203 -- the bank of the reference organisation reads what its lease expects.
export 'bank_accounts_and_returns.dart' show DemoExpectedWiring;
// #5136 4a -- the bills a movement out pays, for the spaces that seed a statement.
export 'bank_line_ends.dart' show DemoPurchaseBankBills;

/// The demo's account at its bank (a valid Swiss IBAN of the demo).
const demoBankIban = 'CH9300762011623852957';

/// #5285 -- the Demo's savings account, and the 2,000.00 the current account moves to it.
const demoSavingsIban = 'CH5604835012345678009';
const _demoSavingsCents = 200000;

/// #5136 -- made-up amounts of the Demo's statement: the card provider's payout and the bank's fee.
const _demoPayoutCents = 18640;
const _demoBankFeeCents = 950;

/// #5201 -- the internet of the month, debited with no bill behind it.
const _demoInternetCents = 4990;

/// #5203 -- the lessor's debit of the month: the lease's rent and service charge advance (demo_lease_seed.dart) in
/// one debit; one bill recorded from it is matched to both.
const _demoRentAndChargesCents = 222000 + 15000;

/// BK1 (#5213) -- made-up: a customer's one transfer for three invoices, declared in Me and accepted.
const _demoDeclaredCents = 36000;

/// Made-up: two payments by PayPal the owner recorded on their days, and what PayPal paid out of them.
const _demoPaypalCents = (first: 7820, second: 6000);
const _demoPaypalPayoutCents = 13563;

/// The demo space's last statement: two open invoices paid with their printed references (QR, RF), a third with its
/// number in the text, one transfer whose
/// payer gave neither, a reimbursement and a supplier's bill going out and that transfer coming back (#5286), the card
/// provider's payout arriving (L6), what the terminal's bank paid for a weekend at the till, the bank's monthly fee to set aside (L8), a customer's transfer already declared
/// for three invoices (#5213), and the refund of a credit note going out (#5204).
FakeBankStatementRepository seedDemoBankStatements(
  DemoMoney money,
  DateTime today, {
  DemoBankBills? bills,
}) {
  // #5136 4a -- the space's own bills, which a movement out may pay.
  final repo = FakeBankStatementRepository(money: money, today: today)..bills = bills;
  // #5201 -- a line reads the bill recorded from it.
  if (bills case final DemoBankBillSources sources) repo.billOfLine = sources.billOfLine;
  final open = openInvoices(
    money.invoices.where((i) => i.workspaceId == 'ws-1'),
    money.invoiceMatchesStore,
  )..sort((a, b) => b.issuedAt.compareTo(a.issuedAt));
  final day = DateTime.utc(today.year, today.month, today.day);
  final currency = open.isEmpty ? 'EUR' : open.first.currency;
  // #5202 -- the next two open bills, which one transfer pays together.
  final pair = (bills?.openBills(currency) ?? const <BillCandidate>[]).skip(1).take(2).toList();
  BankLine line(
    int n,
    int cents, {
    String reference = '', String text = '', String payer = '',
    BankLineKind? kind,
  }) => BankLine(
    position: n,
    bookingDate: day,
    valueDate: day,
    amountCents: cents,
    currency: currency,
    transactionId: 'DEMO-$n',
    counterpartyName: payer,
    reference: reference,
    remittance: text,
    kind: kind,
  );
  // A QR reference keeps only the number's digits, so two numbers that
  // differ by their letters share one; the demo pays an invoice whose
  // reference is its own.
  String? qrr(OpenInvoice i) => i.frozenQrr ?? qrrReferenceOf(i.number);
  final byQr = open
      .where(
        (i) =>
            qrr(i) != null && open.where((o) => qrr(o) == qrr(i)).length == 1,
      )
      .firstOrNull;
  final byRf = open
      .where((i) => i != byQr && scorReferenceOf(i.number) != null)
      .firstOrNull;
  // the third sure match: its payer gave no reference and wrote the number of the invoice in the text
  final byNumber = open
      .where((i) => i != byQr && i != byRf && i.currency == currency && i.number.isNotEmpty)
      .firstOrNull;
  final lines = <BankLine>[
    if (byQr != null)
      line(1, byQr.dueCents, reference: qrr(byQr)!, payer: byQr.memberName),
    if (byRf != null)
      line(
        2,
        byRf.dueCents,
        reference: scorReferenceOf(byRf.number)!,
        payer: byRf.memberName,
      ),
    line(3, 4200, text: 'Thanks for the coffee corner', payer: 'Studio Lumen'),
    if (byNumber != null)
      line(15, byNumber.dueCents, text: 'Invoice ${byNumber.number}', payer: byNumber.memberName),
    line(4, -1500, text: 'Reimbursement REIMB-1', payer: 'Studio Lumen'),
    // #5136 L5 -- a transfer to a supplier for what remains of an open bill: it pays the bill from the line. #5286 --
    // the bank brings it back the same day: once the return is confirmed, the bill is due again.
    if (bills?.openBills(currency).firstOrNull case final b?) ...[
      line(5, -b.remainingCents, text: b.reference.isEmpty ? 'Transfer' : 'Invoice ${b.reference}', payer: b.supplier),
      line(13, b.remainingCents, text: 'Returned transfer', payer: b.supplier, kind: BankLineKind.returnedDirectDebit),
    ],
    // #5136 L6 -- the card provider's payout of the week, which the provider reported (below).
    line(6, _demoPayoutCents,
        text: 'STRIPE PAYOUT po_DEMO_1', payer: 'Stripe Payments Europe', kind: BankLineKind.transfer),
    // #5136 L8 -- the bank's monthly fee: set aside, nothing recorded. #5205 -- the bank's label names it a fee.
    line(7, -_demoBankFeeCents, text: 'Monthly account fee', payer: 'Postfinance', kind: BankLineKind.fee),
    // BK1 (#5213) -- one transfer for three invoices, which the customer already declared (below).
    line(8, _demoDeclaredCents, text: 'Invoices March to May', payer: 'Atelier Nord'),
    // #5201 -- the internet of the month, debited with no bill behind it: the bill is recorded from the line.
    line(10, -_demoInternetCents, text: 'Fibre subscription', payer: 'Fibre Nord'),
    line(14, -_demoRentAndChargesCents, text: 'Loyer et charges', payer: 'SCI LES REMPARTS'),
    // #5202 -- one transfer for two bills of the space: each is paid from it in turn.
    if (pair.length == 2)
      line(11, -(pair[0].remainingCents + pair[1].remainingCents), text: 'Two invoices', payer: pair[0].supplier),
    _demoCardPayout(day, currency),
    line(17, _demoPaypalPayoutCents, text: 'PAYPAL TRANSFER', payer: 'PayPal Europe', kind: BankLineKind.transfer),
    _demoToSavings(day, currency), // #5285 -- the other side is _demoSavingsStatement
    // BK1 (#5204) -- the refund paid on a credit note, when the space refunded one.
    if (_refunded(money, currency) case final r?)
      line(9, -r.amountCents, text: 'Refund ${r.number}', payer: r.customer),
  ];
  repo.declaredPayments.add((
    payment: DeclaredPayment(
      id: 'demo-declared-1',
      memberId: '',
      payer: 'Atelier Nord',
      amountCents: _demoDeclaredCents,
      paidOn: DateTime.utc(day.year, day.month, day.day - 2), // the customer said: two days before
      invoiceNumbers: const ['DEMO-031', 'DEMO-032', 'DEMO-033'],
    ),
    currency: currency,
  ));
  repo.recordedPayments.addAll(_demoRecordedByHand(day));
  repo.payouts.add((
    payout: PayoutCandidate(
      id: 'demo-payout-1',
      provider: 'stripe',
      reference: 'po_DEMO_1',
      amountCents: _demoPayoutCents,
      arrivalDate: DateTime.utc(day.year, day.month, day.day - 1), // the provider said: the day before
    ),
    currency: currency,
  ));
  // A reimbursement reported as made, which the movement out reconciles.
  repo.reportedPayments.add((
    payment: OutgoingCandidate(
      id: 'demo-outgoing-1',
      amountCents: 1500,
      paidOn: day,
      reference: 'REIMB-1',
      payee: 'Studio Lumen',
    ),
    currency: currency,
  ));
  final statement = BankStatement(
    format: BankFileFormat.camt054,
    account: demoBankIban,
    currency: currency,
    statementId: 'DEMO-NTFCTN-1',
    lines: lines,
  );
  // The seed is the import of one file, by the same rules as any other.
  repo
    ..seedStatement(statement, sha256.convert(utf8.encode('demo-statement')).toString(), 'demo-camt054.xml')
    ..seedStatement(
      _demoSavingsStatement(day, currency),
      sha256.convert(utf8.encode('demo-savings-statement')).toString(),
      'demo-savings-camt054.xml',
    )
    ..accountNames.addAll({'name:$demoBankIban': 'Postfinance', 'name:$demoSavingsIban': 'Savings'});
  _seedEntries(repo, day, currency);
  return repo;
}

/// Imports into [repo] what the bank did last month without a bill: its charge, booked; interest received, still open;
/// and a card payment nobody knows, to clarify. After it the two files of the reconciliation report.
void _seedEntries(FakeBankStatementRepository repo, DateTime day, String currency) {
  final last = DateTime.utc(day.year, day.month, 0);
  BankLine line(int n, int cents, String text, String payer, {String iban = ''}) => BankLine(
    position: n,
    bookingDate: last,
    valueDate: last,
    amountCents: cents,
    currency: currency,
    transactionId: 'DEMO-ENTRY-$n',
    counterpartyName: payer,
    counterpartyIban: iban,
    remittance: text,
  );
  final statement = BankStatement(
    format: BankFileFormat.camt054,
    account: demoBankIban,
    currency: currency,
    statementId: 'DEMO-NTFCTN-0',
    lines: [
      line(1, -_demoBankFeeCents, 'Monthly account fee', 'Postfinance'),
      line(2, 320, 'Interest', 'Postfinance'),
      line(3, -6400, 'CARD 4412 PARKING', 'City Parking'),
    ],
  );
  final digest = sha256.convert(utf8.encode('demo-entries')).toString();
  final lines = repo.allLinesOf(repo.seedStatement(statement, digest, 'demo-last-month-camt054.xml').statementId);
  repo
    ..seedCost(lines[0], const ExpenseCategory(
      id: 'ws-1-cat-${BuiltInExpenseCategory.bankCharges}',
      code: BuiltInExpenseCategory.bankCharges,
      label: '',
      sortOrder: 0,
      builtIn: true,
      retired: false,
    ))
    ..changeLine(lines[2], (l) => l.copyWith(
      booked: BankLineBooked(toClarify: BankToClarify(day: day, note: 'Whose card was this?')),
    ));
  _seedReportFile(repo, demoReconciliationStatementXml, 'demo-report-camt053.xml');
  // the next one of that account opens with 50.00 less: a statement between the two was never imported
  _seedReportFile(repo, demoLaterStatementXml, 'demo-report-2-camt053.xml');
}

/// Imports the file [xml], whose balances are fixture facts, into [repo] and keeps its original.
void _seedReportFile(FakeBankStatementRepository repo, String xml, String name) {
  final bytes = utf8.encode(xml);
  final digest = sha256.convert(bytes).toString();
  final statement = parseBankFile(
    bytes,
    format: BankFileFormat.camt053,
    limits: const BankFileLimits(maxBytes: 100000, maxLines: 100),
  );
  repo.originals['ws-1/$digest'] = Uint8List.fromList(bytes);
  repo.seedStatement(statement, digest, name);
}

/// What the bank of the card terminal paid on a Monday for the weekend at the till, less its charge.
BankLine _demoCardPayout(DateTime day, String currency) {
  final paid = demoCardPayout(day);
  return BankLine(
    position: 16,
    bookingDate: paid.day,
    valueDate: paid.day,
    amountCents: paid.minor,
    currency: currency,
    transactionId: 'DEMO-16',
    counterpartyName: 'Postfinance',
    remittance: 'CARD TERMINAL',
    kind: BankLineKind.transfer,
  );
}

/// #5285 -- the current account's 2,000.00 to the savings account, two days before it arrives there.
BankLine _demoToSavings(DateTime day, String currency, [int daysBefore = 2]) => BankLine(
  position: 12,
  bookingDate: DateTime.utc(day.year, day.month, day.day - daysBefore),
  valueDate: DateTime.utc(day.year, day.month, day.day - daysBefore),
  amountCents: -_demoSavingsCents,
  currency: currency,
  transactionId: 'DEMO-12',
  counterpartyName: 'Atelier du Marché',
  remittance: 'To savings',
  kind: BankLineKind.transfer,
);

/// #5285 -- the savings account's statement: the 2,000.00 arrives, the other side of line 12 of the current account.
BankStatement _demoSavingsStatement(DateTime day, String currency) => BankStatement(
  format: BankFileFormat.camt054,
  account: demoSavingsIban,
  currency: currency,
  statementId: 'DEMO-SAVINGS-1',
  lines: [
    BankLine(
      position: 1,
      bookingDate: day,
      valueDate: day,
      amountCents: _demoSavingsCents,
      currency: currency,
      transactionId: 'DEMO-SAVINGS-1',
      counterpartyName: 'Atelier du Marché',
      remittance: 'From the current account',
      kind: BankLineKind.transfer,
    ),
  ],
);

/// BK1 (#5204) -- the first credit note of the Demo's space refunded and confirmed, in [currency].
({String number, String customer, int amountCents})? _refunded(DemoMoney money, String currency) {
  for (final i in money.invoices) {
    final m = money.invoiceMatchesStore[i.id];
    if (i.workspaceId == 'ws-1' && i.totalCents < 0 && !i.isVoided && i.currency == currency &&
        m != null && m.settles == MatchResolution.refunded && !m.pending) {
      return (number: i.number, customer: i.memberName, amountCents: m.paidCents);
    }
  }
  return null;
}


// #5285 -- the Demo's transfer between its own accounts, by the server's rules
// (pair_bank_lines_v1, 1217): a debit of one account and a credit of another,
// of one amount and currency, within the matching window, each open or set
// aside alone as a transfer between own accounts, are proposed to each other,
// the bank's transfers first; paired, both are set aside as such and name each
// other, and nothing is booked. Reopening either frees both. Every refusal is
// the server's.
Never _refusePair(String code, String message) =>
    throw PostgrestException(message: message, code: code);

/// The pair command and the undo of a pair over the Demo's bank repository.
mixin DemoBankLinePairs on DemoBankLineCloses {
  @override
  BankLineStatus changeLine(
    String lineId,
    StoredBankLine Function(StoredBankLine line) change,
  );

  /// The account a line's statement was imported into ([scope]), and its name.
  ({String scope, String name}) accountOfLine(String lineId);

  /// The space's matching window (bank.match_window_days).
  int pairWindowDays = SettingDefaults.bankMatchWindowDays;

  /// The lines paired, by request id.
  final pairs = <String, Set<String>>{};

  /// [line] as the other side of a transfer, read from its own account.
  BankPairLine pairLineOf(StoredBankLine line) => BankPairLine(
    id: line.id,
    statementId: statementOf(line.id),
    valueDate: line.valueDate,
    amountCents: line.amountCents,
    account: accountOfLine(line.id).name,
    counterpartyName: line.counterpartyName,
    kind: line.kind,
  );

  String statementOf(String lineId);

  /// Open and carrying nothing, or set aside alone as a transfer between own accounts.
  bool _alone(StoredBankLine l) =>
      l.pairedLine == null &&
      ((l.status == BankLineStatus.open &&
              l.payments.isEmpty &&
              l.supplierMoney.refunds.isEmpty &&
              !l.tillMoney.carries) ||
          (l.status == BankLineStatus.setAside &&
              l.setAside?.kind == BankSetAsideKind.ownTransfer));

  bool _fit(StoredBankLine a, StoredBankLine b) =>
      a.currency == b.currency &&
      accountOfLine(a.id).scope != accountOfLine(b.id).scope &&
      bankLinesPair(
        amountCents: a.amountCents,
        valueDate: a.valueDate,
        other: pairLineOf(b),
        windowDays: pairWindowDays,
      );

  /// [l] with the lines of the other accounts that could be its other side, the bank's transfers first.
  StoredBankLine withPairCandidates(StoredBankLine l) {
    if (!_alone(l)) return l;
    bool transfer(StoredBankLine o) =>
        o.kind == BankLineKind.transfer ||
        o.kind == BankLineKind.instantTransfer;
    int days(StoredBankLine o) =>
        o.valueDate.difference(l.valueDate).inDays.abs();
    final fit =
        [
          for (final o in allLines)
            if (o.id != l.id && _alone(o) && _fit(l, o)) o,
        ]..sort((a, b) {
          final byKind = (transfer(a) ? 0 : 1).compareTo(transfer(b) ? 0 : 1);
          if (byKind != 0) return byKind;
          final byDay = days(a).compareTo(days(b));
          return byDay != 0 ? byDay : a.id.compareTo(b.id);
        });
    return l.copyWith(pairCandidates: [for (final o in fit) pairLineOf(o)]);
  }

  @override
  Future<BankLineStatus?> pairLines(
    String lineId, {
    required String otherLineId,
    required String requestId,
  }) async {
    final line = lineOf(lineId);
    final other = lineOf(otherLineId);
    if (line.isMoneyIn || other.isMoneyIn) {
      demoRequireIssueRight(allowed: mayUnmatch());
    }
    if (pairs[requestId] case final done?) {
      if (!done.containsAll({lineId, otherLineId})) {
        _refusePair(
          DkCode.dkg30,
          'this request id was already used for a different request',
        );
      }
      return line.status;
    }
    for (final l in [line, other]) {
      if (l.status == BankLineStatus.review ||
          l.status == BankLineStatus.duplicate) {
        _refusePair(DkCode.dkb02, 'review this movement first');
      }
    }
    if (!_fit(line, other)) {
      _refusePair(DkCode.dkb02, 'these movements are not the two sides of one transfer');
    }
    if (!_alone(line) || !_alone(other)) {
      _refusePair(DkCode.dkb01, 'this movement is not open');
    }
    pairs[requestId] = {lineId, otherLineId};
    for (final (side, to) in [(line, other), (other, line)]) {
      changeLine(
        side.id,
        (l) => l.copyWith(
          status: BankLineStatus.setAside,
          end: (
            payout: null,
            setAside:
                l.setAside ??
                const BankSetAside(kind: BankSetAsideKind.ownTransfer),
          ),
          pair: (line: pairLineOf(to)),
          pairCandidates: const [],
        ),
      );
    }
    return lineOf(lineId).status;
  }

  /// Reopening either side of a pair frees both.
  @override
  Future<BankLineStatus?> reopen(
    String lineId, {
    required String reason,
    required String requestId,
  }) async {
    final other = lineOf(lineId).pairedLine?.id;
    if (other != null && lineOf(other).isMoneyIn) {
      demoRequireIssueRight(allowed: mayUnmatch());
    }
    final status = await super.reopen(
      lineId,
      reason: reason,
      requestId: requestId,
    );
    if (other != null && status == BankLineStatus.open) {
      changeLine(lineId, (l) => l.copyWith(pair: (line: null)));
      changeLine(
        other,
        (l) => l.copyWith(
          status: BankLineStatus.open,
          end: (payout: null, setAside: null),
          pair: (line: null),
        ),
      );
    }
    return status;
  }
}

/// A fictional statement of a house, with two movements awaiting reconciliation.
FakeBankStatementRepository seedCityBankStatement(
  DemoMoney money,
  DateTime now,
  String city,
  String currency,
) {
  final bank = FakeBankStatementRepository(money: money, today: now);
  final day = DateTime.utc(now.year, now.month, now.day - 1);
  bank.seedStatement(
    BankStatement(
      format: BankFileFormat.camt054,
      account: 'DEMO-$city-ACCOUNT',
      currency: currency,
      statementId: 'DEMO-$city-STATEMENT',
      lines: [
        BankLine(
          position: 1,
          bookingDate: day,
          valueDate: day,
          amountCents: 4200,
          currency: currency,
          transactionId: '$city-receipt',
          counterpartyName: 'Demo visitor',
          remittance: 'Day-use enquiry',
        ),
        BankLine(
          position: 2,
          bookingDate: day,
          valueDate: day,
          amountCents: -1900,
          currency: currency,
          transactionId: '$city-charge',
          counterpartyName: 'Demo bank',
          remittance: 'Monthly banking charge',
        ),
      ],
    ),
    sha256.convert(utf8.encode('demo-bank-$city')).toString(),
    '$city-demo-statement.xml',
  );
  return bank;
}

/// The two payments the owner recorded by hand, [day] being the day of the movement that pays them out.
List<RecordedPayment> _demoRecordedByHand(DateTime day) {
  DateTime before(int days) => DateTime.utc(day.year, day.month, day.day - days);
  return [
    RecordedPayment(
      id: 'demo-recorded-1',
      cents: _demoPaypalCents.first,
      paidOn: before(4),
      payer: 'Studio Lumen',
      method: PaymentMethod.paypal.wireName,
      invoiceNumbers: const ['DEMO-034'],
    ),
    RecordedPayment(
      id: 'demo-recorded-2',
      cents: _demoPaypalCents.second,
      paidOn: before(3),
      payer: 'Atelier Nord',
      method: PaymentMethod.paypal.wireName,
      invoiceNumbers: const ['DEMO-035'],
    ),
  ];
}
