// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The code a customer in the euro area scans to pay an invoice: the bank app
// reads account, amount and invoice number from it. Pure Dart. The text is the
// European Payments Council's (EPC069-12, version 2).
import 'dart:convert' show utf8;

import 'package:characters/characters.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isEuroFormatCurrency;
import 'package:meta/meta.dart';

import '../../workspace/domain/payment_details_check.dart';
import 'invoice_balance.dart';
import 'swiss_qr_bill_invoice.dart';

/// The most characters the guideline allows for the name and the remittance text, and bytes for the whole text.
const _maxName = 70, _maxRemittance = 140, _maxBytes = 331;

/// The largest amount a transfer may ask for: 999,999,999.99.
const _maxCents = 99999999999;

/// A transfer in euros as its code carries it: who is paid, on which account, how much and for which invoice.
@immutable
class CreditTransferCode {
  const CreditTransferCode._({
    required this.name,
    required this.iban,
    required this.amountCents,
    required this.remittance,
  });

  /// The transfer of [amountCents] to [iban], with [name] and [remittance] cut to what the code can hold.
  factory CreditTransferCode({
    required String name,
    required String iban,
    required int amountCents,
    required String remittance,
  }) {
    CreditTransferCode of(String name, String remittance) => CreditTransferCode._(
      name: name,
      iban: iban.replaceAll(RegExp(r'[\s-]'), '').toUpperCase(),
      amountCents: amountCents,
      remittance: remittance,
    );
    var code = of(_cut(name, _maxName), _cut(remittance, _maxRemittance));
    // The name gives way first, down to one letter: the bank page finds the invoice by its number. One letter can
    // itself be too long, so the cutting ends where nothing is left to cut.
    while (!code.fits && (code.name.characters.length > 1 || code.remittance.isNotEmpty)) {
      code = code.name.characters.length > 1
          ? of(_withoutLast(code.name), code.remittance)
          : of(code.name, _withoutLast(code.remittance));
    }
    return code;
  }

  /// Who is paid, at most 70 characters.
  final String name;

  /// The account, without spaces.
  final String iban;

  /// What is to be transferred, in cents.
  final int amountCents;

  /// What the transfer says it is for: the invoice number, at most 140 characters.
  final String remittance;

  /// Whether the text stays within the bytes a code may hold; a bank app refuses a longer one.
  bool get fits => utf8.encode(text).length <= _maxBytes;

  /// The text of the code, line by line; it ends on the remittance text.
  String get text => [
    'BCD',
    '002',
    '1', // UTF-8
    'SCT',
    '', // the bank's own code: not needed inside the euro area
    name,
    iban,
    'EUR${amountCents ~/ 100}.${(amountCents % 100).toString().padLeft(2, '0')}',
    '', // purpose
    '', // structured reference: the invoice number goes as free text
    remittance,
  ].join('\n');
}

/// [text] without its last character.
String _withoutLast(String text) => text.characters.skipLast(1).string.trimRight();

/// [raw] on one line and at most [max] characters long, never cut between a letter and its accent.
String _cut(String raw, int max) {
  final kept = StringBuffer();
  var length = 0;
  for (final letter in raw.replaceAll(RegExp(r'\s+'), ' ').trim().characters) {
    // Banks count a separate accent as a character of its own.
    length += letter.runes.length;
    if (length > max) break;
    kept.write(letter);
  }
  return kept.toString().trimRight();
}

/// The code [invoice] is paid with, or null where it has none: another currency, void, a credit note, a [proforma],
/// carried by another invoice, nothing left to pay in [owed], an account that is missing or fails its check digits
/// ([pay]), a payment slip of the seller's country applies ([workspaceCountry] as for that slip), or a name and number
/// that cannot be cut to fit.
CreditTransferCode? creditTransferCodeOf(
  Invoice invoice, {
  required InvoiceBalance owed,
  required PaymentInstructions pay,
  required String workspaceCountry,
  bool proforma = false,
}) {
  final amount = owed.stillDueCents;
  final seller = invoice.sellerParty?.name ?? '';
  final name = seller.trim().isNotEmpty ? seller : invoice.workspaceName;
  if (proforma ||
      !isEuroFormatCurrency(invoice.currency) ||
      invoice.isVoided ||
      invoice.isFolded ||
      invoice.totalCents <= 0 ||
      invoice.number.trim().isEmpty ||
      name.trim().isEmpty ||
      amount <= 0 ||
      amount > _maxCents ||
      !_accountHolds(pay.iban)) {
    return null;
  }
  final slip = swissQrBillOf(
    invoice,
    iban: pay.iban,
    qrIban: pay.qrIban,
    workspaceCountry: workspaceCountry,
  );
  if (slip != null) return null;
  final code = CreditTransferCode(name: name, iban: pay.iban, amountCents: amount, remittance: invoice.number);
  // A code without a payee or without the invoice's number would send money nobody can place.
  return code.fits && code.name.isNotEmpty && code.remittance.isNotEmpty ? code : null;
}

/// Whether [iban] is given and passes the check the payment settings hold it to.
bool _accountHolds(String iban) =>
    iban.trim().isNotEmpty && !paymentDetailProblems(PaymentInstructions(iban: iban), null).containsKey('iban');
