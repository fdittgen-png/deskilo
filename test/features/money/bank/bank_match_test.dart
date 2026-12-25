// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which open invoice a movement of money in is suggested for, and which
// movements may be confirmed together (#2380): the invoice's QR or RF
// reference first, its number in the text next, the same amount from a
// payer named like the member within the window last; a reference two
// invoices share confirms nothing at once, and money out, a duplicate or a
// settled movement is suggested nothing.
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _rules = PaymentReferenceRules(accountCountries: {'CH', 'LI'});

Invoice _invoice(
  String number, {
  int total = 12000,
  String currency = 'CHF',
  String member = 'Jean Dupont',
  DateTime? issued,
}) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws',
  memberId: 'm-$member',
  number: number,
  issuedAt: issued ?? DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: total,
  currency: currency,
  memberName: member,
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

StoredBankLine _line({
  int amount = 12000,
  String reference = '',
  String remittance = '',
  String payer = '',
  BankLineStatus status = BankLineStatus.open,
  String currency = 'CHF',
}) => StoredBankLine(
  id: 'l',
  position: 1,
  bookingDate: DateTime.utc(2026, 10, 20),
  valueDate: DateTime.utc(2026, 10, 20),
  amountCents: amount,
  currency: currency,
  status: status,
  reference: reference,
  remittance: remittance,
  counterpartyName: payer,
);

/// What the work list suggests for [line] alone.
List<BankMatchSuggestion> suggestMatches(
  StoredBankLine line,
  List<OpenInvoice> open, {
  required int windowDays,
}) => BankWorkList([line], open, windowDays: windowDays).items.single.suggestions;

/// What the work list would confirm in one press for [line] alone.
BankMatchSuggestion? sureMatchOf(
  StoredBankLine line,
  List<OpenInvoice> open, {
  required int windowDays,
}) => BankWorkList([line], open, windowDays: windowDays).items.single.sureMatch;

void main() {
  final a = _invoice('INV-2026-0042');
  final b = _invoice('INV-2026-0043', total: 8050, member: 'Studio Lumen');
  final open = openInvoices([a, b], const {});

  test('the QR reference of the invoice number names it', () {
    final s = suggestMatches(
      _line(reference: qrrReferenceOf(a.number)!),
      open,
      windowDays: 60,
    );
    expect(s.first.invoice.id, a.id);
    expect(s.first.basis, BankMatchBasis.qrReference);
  });

  test('the RF creditor reference names it, and is confirmable when the '
      'amount is what is still due', () {
    final line = _line(amount: 8050, reference: scorReferenceOf(b.number)!);
    expect(
      suggestMatches(line, open, windowDays: 60).first.basis,
      BankMatchBasis.creditorReference,
    );
    expect(sureMatchOf(line, open, windowDays: 60)?.invoice.id, b.id);
    expect(
      sureMatchOf(
        _line(amount: 8000, reference: scorReferenceOf(b.number)!),
        open,
        windowDays: 60,
      ),
      isNull,
      reason: 'an amount that differs is the person\'s resolution to choose',
    );
  });

  test('a reference in the free text counts like a structured one', () {
    final s = suggestMatches(
      _line(remittance: 'Facture ${scorReferenceOf(a.number)} merci'),
      open,
      windowDays: 60,
    );
    expect(s.first.basis, BankMatchBasis.creditorReference);
  });

  test('the invoice number as a whole word, never inside a longer one', () {
    expect(
      suggestMatches(_line(remittance: 'payment inv-2026-0042'), open, windowDays: 60)
          .single
          .basis,
      BankMatchBasis.invoiceNumber,
    );
    expect(
      suggestMatches(_line(remittance: 'INV-2026-00421'), open, windowDays: 60),
      isEmpty,
    );
  });

  test('the number in the text with exactly what is owed is sure; another amount is not', () {
    expect(sureMatchOf(_line(remittance: 'Invoice INV-2026-0042'), open, windowDays: 60)?.invoice.id, a.id);
    for (final amount in [11999, 12001]) {
      expect(sureMatchOf(_line(amount: amount, remittance: 'INV-2026-0042'), open, windowDays: 60), isNull);
    }
    expect(sureMatchOf(_line(payer: 'Jean Dupont'), open, windowDays: 60), isNull, reason: 'the amount alone names nothing');
    expect(sureMatchOf(_line(remittance: 'INV-2026-0042', currency: 'EUR'), open, windowDays: 60), isNull);
  });

  test('two candidates in the text are not sure, whichever has the amount', () {
    final line = _line(remittance: 'INV-2026-0042 / INV-2026-0043');
    expect(suggestMatches(line, open, windowDays: 60), hasLength(2));
    expect(sureMatchOf(line, open, windowDays: 60), isNull);
  });

  test('an invoice that two movements name is sure for neither', () {
    final twice = BankWorkList([
      _line(remittance: 'INV-2026-0042'),
      _line(amount: 500, remittance: 'rest of INV-2026-0042'),
      _line(amount: 8050, remittance: 'INV-2026-0043'),
    ], open, windowDays: 60);
    expect([for (final i in twice.sureBatch) i.sureMatch!.invoice.id], [b.id]);
  });

  test('the same amount from a payer named like the member, within the '
      'window only', () {
    final line = _line(amount: 8050, payer: 'STUDIO LUMEN SARL');
    expect(
      suggestMatches(line, open, windowDays: 60).single.basis,
      BankMatchBasis.amount,
    );
    expect(suggestMatches(line, open, windowDays: 10), isEmpty);
    expect(
      suggestMatches(_line(amount: 8050, payer: 'Someone Else'), open, windowDays: 60),
      isEmpty,
    );
    expect(sureMatchOf(line, open, windowDays: 60), isNull);
  });

  test('two invoices whose numbers share their digits share a QR reference: '
      'both are suggested, none is confirmed at once', () {
    final f = _invoice('F-2026-0402');
    final u = _invoice('U-2026-04-02');
    final both = openInvoices([f, u], const {});
    final line = _line(reference: qrrReferenceOf(f.number)!);
    expect(suggestMatches(line, both, windowDays: 60), hasLength(2));
    expect(sureMatchOf(line, both, windowDays: 60), isNull);
  });

  test('money out, another currency, a duplicate or a settled movement is '
      'suggested nothing', () {
    final ref = qrrReferenceOf(a.number)!;
    for (final line in [
      _line(amount: -12000, reference: ref),
      _line(reference: ref, currency: 'EUR'),
      _line(reference: ref, status: BankLineStatus.duplicate),
      _line(reference: ref, status: BankLineStatus.matched),
      _line(reference: ref, status: BankLineStatus.review),
    ]) {
      expect(suggestMatches(line, open, windowDays: 60), isEmpty);
    }
    expect(
      suggestMatches(_line(reference: ref, status: BankLineStatus.recorded), open, windowDays: 60),
      isNotEmpty,
      reason: 'a recorded payment is matched again after a rejection',
    );
  });

  test('what is still open: a partial owes its remainder; a void, a credit '
      'note, a pending or full match owes nothing here', () {
    InvoiceMatch m(String id, String res, int paid, {String status = 'confirmed'}) =>
        InvoiceMatch(
          invoiceId: id,
          paidCents: paid,
          resolution: res,
          status: status,
          matchedAt: DateTime.utc(2026, 10, 2),
        );
    final partial = _invoice('P-1');
    final pending = _invoice('P-2');
    final paid = _invoice('P-3');
    final credit = _invoice('C-1', total: -500);
    final result = openInvoices(
      [partial, pending, paid, credit],
      {
        partial.id: m(partial.id, 'under_accepted', 2000),
        pending.id: m(pending.id, 'exact', 12000, status: 'pending'),
        paid.id: m(paid.id, 'exact', 12000),
      },
    );
    expect(result.single.id, partial.id);
    expect(result.single.dueCents, 10000);
  });

  test('a credit note lowers what a movement may settle; an invoice its '
      'credit notes cover is offered no more', () {
    Invoice credit(String number, Invoice of, int cents) =>
        _invoice(number, total: -cents).copyWith(creditOfInvoiceId: of.id);
    final paidInPart = _invoice('P-1', total: 373680);
    final unpaid = _invoice('P-2');
    final covered = _invoice('P-3');
    final result = openInvoices(
      [
        paidInPart,
        unpaid,
        covered,
        credit('C-1', paidInPart, 17760),
        credit('C-2', unpaid, 2000),
        credit('C-3', covered, 12000),
      ],
      {
        paidInPart.id: InvoiceMatch(
          invoiceId: paidInPart.id,
          paidCents: 200000,
          resolution: 'under_accepted',
          matchedAt: DateTime.utc(2026, 10, 2),
        ),
      },
    );
    expect(
      {for (final o in result) o.number: o.dueCents},
      {'P-1': 155920, 'P-2': 10000},
    );
  });

  test('the window edge: issued exactly windowDays before the movement '
      'counts, a day earlier does not', () {
    final edge = _invoice('E-1', total: 4400, member: 'Studio Lumen', issued: DateTime.utc(2026, 9, 20));
    final open = openInvoices([edge], const {});
    final line = _line(amount: 4400, payer: 'Studio Lumen');
    expect(suggestMatches(line, open, windowDays: 30), hasLength(1));
    expect(suggestMatches(line, open, windowDays: 29), isEmpty);
  });

  test('a legal form shared by two companies does not make them one payer', () {
    final open = openInvoices([_invoice('L-1', total: 900, member: 'Atelier Nord SARL')], const {});
    expect(
      suggestMatches(_line(amount: 900, payer: 'Boulangerie Sud SARL'), open, windowDays: 60),
      isEmpty,
    );
  });

  test('an over-payment by reference is suggested, never confirmed at once; '
      'a void invoice owes nothing', () {
    final line = _line(amount: 13000, reference: qrrReferenceOf(a.number)!);
    expect(suggestMatches(line, open, windowDays: 60).single.invoice.id, a.id);
    expect(sureMatchOf(line, open, windowDays: 60), isNull);
    final voided = _invoice('V-1').copyWith(voidedAt: DateTime.utc(2026, 10, 3));
    expect(openInvoices([voided], const {}), isEmpty);
  });

  group('#2380 — the QR reference frozen at issue (0677)', () {
    // Two numbers whose digits are the same: they derive one reference.
    const fFrozen = '100000000000000000000000416';
    const uFrozen = '100000000000000000000000424';
    final f = _invoice('F-2026-0402').copyWith(
      legalSnapshot: const {'qrr': fFrozen},
    );
    final u = _invoice('U-2026-04-02').copyWith(
      legalSnapshot: const {'qrr': uFrozen},
    );
    final legacy = _invoice('F-2025-0007');

    test('the hand-built frozen references are valid QRRs', () {
      expect(isValidQrr(fFrozen), isTrue);
      expect(isValidQrr(uFrozen), isTrue);
      expect(qrrReferenceOf('F-2026-0402'), qrrReferenceOf('U-2026-04-02'));
    });

    test('an invoice reads its frozen reference; an older one, its number\'s',
        () {
      expect(invoiceQrrOf(f.number, f.legalSnapshot), fFrozen);
      expect(invoiceQrrOf(legacy.number, legacy.legalSnapshot),
          qrrReferenceOf('F-2025-0007'));
      // A snapshot that holds no valid reference is not trusted.
      expect(invoiceQrrOf('F-1', const {'qrr': '123'}), qrrReferenceOf('F-1'));
    });

    test('each frozen reference names its own invoice, confirmable at once; '
        'the shared derived one no longer names either', () {
      final open = openInvoices([f, u, legacy], const {});
      final toF = _line(reference: fFrozen);
      expect(suggestMatches(toF, open, windowDays: 60).first.invoice.number,
          'F-2026-0402');
      expect(sureMatchOf(toF, open, windowDays: 60)?.invoice.number,
          'F-2026-0402');
      final toU = _line(reference: uFrozen);
      expect(sureMatchOf(toU, open, windowDays: 60)?.invoice.number,
          'U-2026-04-02');
      final derived = _line(reference: qrrReferenceOf('F-2026-0402')!);
      expect(
        suggestMatches(derived, open, windowDays: 60)
            .where((x) => x.basis == BankMatchBasis.qrReference),
        isEmpty,
      );
    });

    test('an older invoice is still matched by the reference it printed', () {
      final open = openInvoices([f, u, legacy], const {});
      final line = _line(reference: qrrReferenceOf('F-2025-0007')!);
      final match = sureMatchOf(line, open, windowDays: 60);
      expect(match?.invoice.number, 'F-2025-0007');
      expect(match?.basis, BankMatchBasis.qrReference);
    });

    test('the QR-bill prints the frozen reference', () {
      final bill = SwissQrBill.forInvoice(
      account: const PaymentAccount(rules: _rules, qrIban: 'CH44 3199 9123 0008 8901 2'),
        creditor: SwissQrAddress.fromLines(country: 'CH',
          name: 'Space',
          streetLine: 'Rue 1',
          postalCode: '1000',
          city: 'Lausanne',
        ),
        debtor: null,
        totalCents: 12000,
        currency: 'CHF',
        invoiceNumber: 'F-2026-0402',
        frozenQrr: fFrozen,
      );
      expect(bill?.referenceType, 'QRR');
      expect(bill?.reference, fFrozen);
    });
  });

  group('#5209 the creditor reference frozen at issue', () {
    // A stored value that differs from the one the number derives, as a
    // later change of the derivation would leave it.
    const stored = 'RF18539007547034';
    final frozen = _invoice('INV-2026-0007', currency: 'EUR').copyWith(
      legalSnapshot: const {'rf': stored},
    );
    final older = _invoice('INV-2025-0001', total: 3000, currency: 'EUR');

    test('the stored value is a valid creditor reference and not the derived '
        'one', () {
      expect(isValidScor(stored), isTrue);
      expect(scorReferenceOf(frozen.number), isNot(stored));
      expect(invoiceRfOf(frozen.number, frozen.legalSnapshot), stored);
      expect(invoiceRfOf(older.number, older.legalSnapshot),
          scorReferenceOf('INV-2025-0001'));
      // A snapshot holding no valid reference is not trusted.
      expect(frozenRfOf(const {'rf': 'RF00X'}), isNull);
    });

    test('an invoice is found by its stored reference, not by the derived '
        'one', () {
      final open = openInvoices([frozen, older], const {});
      final byStored = _line(currency: 'EUR', reference: stored);
      expect(sureMatchOf(byStored, open, windowDays: 60)?.invoice.number,
          'INV-2026-0007');
      expect(
        suggestMatches(byStored, open, windowDays: 60).first.basis,
        BankMatchBasis.creditorReference,
      );
      final byDerived = _line(
        currency: 'EUR',
        reference: scorReferenceOf(frozen.number)!,
      );
      expect(
        suggestMatches(byDerived, open, windowDays: 60)
            .where((x) => x.basis == BankMatchBasis.creditorReference),
        isEmpty,
      );
    });

    test('an invoice without a stored reference is found by the derived one, '
        'as before', () {
      final open = openInvoices([frozen, older], const {});
      final line = _line(
        amount: 3000,
        currency: 'EUR',
        reference: scorReferenceOf(older.number)!,
      );
      final match = sureMatchOf(line, open, windowDays: 60);
      expect(match?.invoice.number, 'INV-2025-0001');
      expect(match?.basis, BankMatchBasis.creditorReference);
    });

    test('the QR-bill and the e-invoice reference print the stored value', () {
      final bill = SwissQrBill.forInvoice(
        account: const PaymentAccount(rules: _rules, iban: 'CH93 0076 2011 6238 5295 7'),
        creditor: SwissQrAddress.fromLines(country: 'CH',
          name: 'Space',
          streetLine: 'Rue 1',
          postalCode: '1000',
          city: 'Lausanne',
        ),
        debtor: null,
        totalCents: 12000,
        currency: 'CHF',
        invoiceNumber: frozen.number,
        frozenRf: stored,
      );
      expect(bill?.referenceType, 'SCOR');
      expect(bill?.reference, stored);
      expect(
        paymentReferenceFor(
          account: 'FR76 3000 6000 0112 3456 7890 189',
          invoiceNumber: frozen.number,
          creditNote: false,
          legalSnapshot: frozen.legalSnapshot,
          rules: _rules,
        ),
        stored,
      );
    });
  });
}
