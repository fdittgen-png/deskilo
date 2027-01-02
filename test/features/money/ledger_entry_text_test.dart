// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The texts the server writes into a customer's account are said in the reader's language, from their facts and, for
// older entries, from the English text stored with them. A credit kept for a customer is never called a credit note.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/invoice_line_text.dart';
import 'package:deskilo/features/money/domain/ledger_entry_text.dart';
import 'package:deskilo/features/money/presentation/ledger_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// An entry of the account with the stored [description] and its [facts].
LedgerEntry _entry(
  String description, {
  LedgerCategory category = LedgerCategory.adjustment,
  LedgerKind kind = LedgerKind.credit,
  Map<String, Object?>? facts,
}) => LedgerEntry(
  id: 'l',
  memberId: 'm',
  kind: kind,
  category: category,
  amountCents: 1000,
  description: description,
  period: '2026-11',
  createdAt: DateTime(2026, 11, 3),
  textFacts: facts,
);

LedgerWords _words(String code) => ledgerWordsOf(lookupAppLocalizations(Locale(code)));

void main() {
  const kept = {
    'kind': 'credit_kept',
    'version': 1,
    'values': {'number': 'INV-7', 'note': 'rounding'},
  };
  const till = {
    'kind': 'till_payment',
    'version': 1,
    'values': {'number': 'R-12', 'invoice': 'INV-7'},
  };

  test('facts and the older stored text say the same sentence', () {
    expect(_words('en').of(_entry('Credit note INV-7 — rounding', facts: kept)), 'Credit kept from INV-7 — rounding');
    expect(_words('en').of(_entry('Credit note INV-7 — rounding')), 'Credit kept from INV-7 — rounding');
    expect(_words('fr').of(_entry('Credit note INV-7')), 'Crédit gardé, issu de INV-7');
    const payment = LedgerCategory.payment;
    const sentence = 'Zahlung R-12 an der Kasse für Rechnung INV-7';
    expect(_words('de').of(_entry('Till payment R-12 of invoice INV-7', category: payment, facts: till)), sentence);
    expect(_words('de').of(_entry('Till payment R-12 of invoice INV-7', category: payment)), sentence);
  });

  test('a credit kept is called a credit note in none of the five languages', () {
    for (final code in ['en', 'fr', 'de', 'es', 'it']) {
      final said = _words(code).of(_entry('Credit note INV-7')).toLowerCase();
      for (final word in ['credit note', 'avoir', 'gutschrift', 'nota de crédito', 'nota di credito']) {
        expect(said, isNot(contains(word)), reason: code);
      }
    }
  });

  test('what a person wrote stays as written, and facts nobody can read leave the stored text', () {
    final words = _words('fr');
    expect(words.of(_entry('Geste commercial')), 'Geste commercial');
    expect(words.of(_entry('Credit note INV-7', category: LedgerCategory.payment)), 'Credit note INV-7');
    expect(words.of(_entry('Credit note INV-7', kind: LedgerKind.charge)), 'Credit note INV-7');
    expect(words.of(_entry('Merci', facts: const {'kind': 'other', 'version': 1, 'values': <String, Object?>{}})), 'Merci');
    expect(words.of(_entry('Merci', facts: const {'kind': 'credit_kept', 'version': 2, 'values': {'number': 'A'}})), 'Merci');
    expect(words.of(_entry('Merci', facts: const {'kind': 'credit_kept', 'version': 1, 'values': {'number': 3}})), 'Merci');
  });

  test('a later invoice that takes the credit says it in its own language', () {
    const line = InvoiceLine(label: 'Credit note INV-7', amountCents: -1000, kind: 'adjustment', text: kept);
    expect(invoiceLineText(const ReportStrings(), line), 'Credit kept from INV-7 — rounding');
  });

  test('the demo keeps the facts the server keeps', () async {
    final money = DemoMoney();
    Invoice invoice() => Invoice(
      id: 'i',
      workspaceId: 'w',
      memberId: 'm',
      number: 'INV-7',
      issuedAt: DateTime(2026, 10),
      title: 'October',
      lines: const [],
      totalCents: 5000,
      currency: 'EUR',
      memberName: 'M',
      memberAddress: '',
      workspaceName: 'W',
      workspaceAddress: '',
      issuerName: 'O',
      signature: '',
    );
    money.invoices.add(invoice());
    money.ledger.add(_entry('Transfer', category: LedgerCategory.payment).copyWith(id: 'pay', amountCents: 6000));
    await money.invoiceCommands.matchInvoice(
      invoiceId: 'i',
      paymentLedgerId: 'pay',
      resolution: MatchResolution.overCreditNote,
    );
    final credit = money.ledger.firstWhere((e) => e.category == LedgerCategory.adjustment);
    expect(credit.amountCents, 1000);
    expect(credit.textFacts, {
      'kind': 'credit_kept',
      'version': 1,
      'values': {'number': 'INV-7'},
    });
    expect(_words('en').of(credit), 'Credit kept from INV-7');
  });
}
