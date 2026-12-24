// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules — the invariant is the text a bank app reads from the code (EPC069-12, version 2)
import 'dart:convert';

import 'package:deskilo/features/money/domain/credit_transfer_code.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/workspace/domain/payment_instructions.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

const _iban = 'FR76 3000 1007 9412 3456 7890 185';
const _swiss = InvoiceParty(name: 'Test AG', street: 'Rue du Lac 1', postalCode: '2501', city: 'Biel', country: 'CH');

Invoice _invoice({
  int totalCents = 373680,
  String currency = 'EUR',
  String name = 'Café Pézenas',
  String number = 'INV-2026-0042',
  String? settledBy,
  DateTime? voidedAt,
  InvoiceParty? seller,
}) => Invoice(
  id: 'i1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: number,
  issuedAt: DateTime(2026, 7, 31),
  title: '2026-07',
  lines: [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: totalCents)],
  totalCents: totalCents,
  currency: currency,
  memberName: 'Ana Martin',
  memberAddress: '',
  workspaceName: name,
  workspaceAddress: '',
  issuerName: '',
  signature: '',
  settledByInvoiceId: settledBy,
  voidedAt: voidedAt,
  sellerParty: seller,
);

InvoiceMatch _paid(int cents, String resolution) => InvoiceMatch(
  invoiceId: 'i1', paidCents: cents, resolution: resolution, matchedAt: DateTime(2026, 8, 10));

CreditTransferCode? _code(
  Invoice invoice, {
  String iban = _iban,
  String country = 'FR',
  InvoiceMatch? match,
  bool proforma = false,
}) => creditTransferCodeOf(
  invoice,
  owed: invoiceBalanceOf(invoice, match),
  pay: PaymentInstructions(iban: iban),
  workspaceCountry: country,
  proforma: proforma,
);

/// One letter to a person, 70 characters to a bank and 280 bytes in the code.
final _oneLongLetter = String.fromCharCodes([0x1F3F4, for (var i = 0; i < 69; i++) 0xE0061]);

void main() {
  test('a name that cannot be cut and does not fit gives no code', () {
    expect(_code(_invoice(name: _oneLongLetter)), isNull);
  });

  test('the text, character by character, for an invoice of 3,736.80', () {
    expect(
      _code(_invoice())!.text,
      'BCD\n002\n1\nSCT\n\nCafé Pézenas\nFR7630001007941234567890185\nEUR3736.80\n\n\nINV-2026-0042',
    );
  });

  test('a part paid: the text asks for the 1,559.20 left, never the total', () {
    final code = _code(_invoice(), match: _paid(217760, 'under_accepted'))!;
    expect(code.amountCents, 155920);
    expect(
      code.text,
      'BCD\n002\n1\nSCT\n\nCafé Pézenas\nFR7630001007941234567890185\nEUR1559.20\n\n\nINV-2026-0042',
    );
  });

  test('a name of 80 characters is cut at 70, an accent stays whole', () {
    final long = 'É' * 80;
    expect(_code(_invoice(name: long))!.text.split('\n')[5], 'É' * 70);
    // the accent as a character of its own: the 70th would be cut from its letter
    final split = '${'a' * 69}e\u{301}${'b' * 9}';
    expect(_code(_invoice(name: split))!.name, 'a' * 69);
  });

  test('never above 331 bytes, the number kept before the name', () {
    final code = _code(_invoice(name: '\u{1F3E2}' * 70, number: 'é' * 200))!;
    expect(utf8.encode(code.text).length, lessThanOrEqualTo(331));
    expect(code.name, isNotEmpty);
    expect(code.remittance, isNotEmpty);
    final short = _code(_invoice(name: '\u{1F3E2}' * 70, number: 'é' * 40))!;
    expect(utf8.encode(short.text).length, lessThanOrEqualTo(331));
    expect(short.remittance, 'é' * 40);
  });

  test('a line break in a name does not move the lines after it', () {
    expect(_code(_invoice(name: 'Test\nSpace'))!.text.split('\n')[5], 'Test Space');
  });

  test('small amounts keep two decimals', () {
    expect(_code(_invoice(totalCents: 5))!.text, contains('\nEUR0.05\n'));
  });

  test('no code where nothing is to be transferred in euros', () {
    final none = {
      'another currency': _code(_invoice(currency: 'CHF')),
      'a credit note': _code(_invoice(totalCents: -5000)),
      'void': _code(_invoice(voidedAt: DateTime(2026, 8))),
      'paid': _code(_invoice(), match: _paid(373680, 'exact')),
      'carried by another invoice': _code(_invoice(settledBy: 'i2')),
      'a proforma': _code(_invoice(), proforma: true),
      'no number': _code(_invoice(number: '')),
      'wrong check digits': _code(_invoice(), iban: 'FR77 3000 1007 9412 3456 7890 185'),
      'no account': _code(_invoice(), iban: ' '),
      'the Swiss slip': _code(_invoice(seller: _swiss), iban: 'CH93 0076 2011 6238 5295 7', country: 'CH'),
    };
    for (final MapEntry(:key, :value) in none.entries) {
      expect(value, isNull, reason: key);
    }
  });
}
