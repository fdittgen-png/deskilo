// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- CFONB 120, the French banks' account statement (relevé AFB): records of 120 characters. 01 is the old
// balance, 04 one movement, 05 a complement of the movement before it (more of its label, its reference), 07 the new
// balance. The account is named by the RIB's parts (bank, branch, account) and read as its IBAN by the country
// add-on; an amount is 13 digits whose last character also carries the sign ('{', 'A'-'I' positive; '}', 'J'-'R'
// negative), with the number of decimals the record states. A file is read whole or refused with the record named.
// Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

import '../../../../core/jurisdiction/installed_bank_statements.dart';
import 'bank_label_kinds.dart';
import 'bank_statement.dart';
import 'bank_values.dart';

/// The length of a CFONB 120 record.
const int cfonbRecordLength = 120;

/// The statement a CFONB 120 [text] carries.
BankStatement readCfonb120(String text) {
  final records = [
    for (final l in text.split(RegExp(r'\r?\n')))
      if (l.trim().isNotEmpty) l,
  ];
  String? account;
  String? currency;
  int? opening;
  int? closing;
  final lines = <BankLine>[];
  final details = <List<String>>[];
  for (final (i, r) in records.indexed) {
    final at = i + 1;
    if (r.length > cfonbRecordLength || r.length < 104) {
      throw BankFileException(
        BankFileProblem.malformed,
        line: at,
        detail: 'a record is 120 characters',
      );
    }
    final record = r.padRight(cfonbRecordLength);
    final code = record.substring(0, 2);
    if (code == '05') {
      if (details.isEmpty) {
        throw BankFileException(
          BankFileProblem.malformed,
          line: at,
          detail: 'a 05 with no movement',
        );
      }
      details.last.add(record.substring(48, 118).trim());
      continue;
    }
    if (code != '01' && code != '04' && code != '07') {
      throw BankFileException(
        BankFileProblem.malformed,
        line: at,
        detail: 'record $code',
      );
    }
    final bank = record.substring(2, 7);
    final branch = record.substring(11, 16);
    final number = record.substring(21, 32).trim();
    final named =
        bankIbanOfParts(bank: bank, branch: branch, account: number) ??
        '$bank/$branch/$number';
    if (account != null && named != account) {
      throw BankFileException(
        BankFileProblem.severalAccounts,
        line: at,
        detail: 'several accounts in one file',
      );
    }
    account = named;
    final ccy = bankCurrency(record.substring(16, 19), line: at);
    if (currency != null && ccy != currency) {
      throw BankFileException(
        BankFileProblem.badCurrency,
        line: at,
        detail: ccy,
      );
    }
    currency = ccy;
    final decimals =
        int.tryParse(record.substring(19, 20)) ??
        (throw BankFileException(
          BankFileProblem.badAmount,
          line: at,
          detail: record.substring(19, 20),
        ));
    final amount = _amount(record.substring(90, 104), decimals, ccy, at);
    switch (code) {
      case '01':
        opening ??= amount;
      case '07':
        closing = amount;
      default:
        details.add([record.substring(48, 79).trim()]);
        lines.add(_movement(record, amount, ccy, at, lines.length + 1));
    }
  }
  if (account == null) {
    throw const BankFileException(BankFileProblem.missingAccount);
  }
  final country = RegExp(r'^[A-Z]{2}\d{2}').hasMatch(account)
      ? account.substring(0, 2)
      : '';
  return BankStatement(
    format: BankFileFormat.cfonb120,
    account: account,
    currency: currency ?? '',
    openingCents: opening,
    closingCents: closing,
    lines: [
      for (final (i, l) in lines.indexed) _labelled(l, details[i], country),
    ],
  );
}

BankLine _movement(
  String r,
  int amount,
  String currency,
  int at,
  int position,
) {
  final booked = _day(r.substring(34, 40), at);
  final value = r.substring(42, 48).trim();
  final entry = r.substring(81, 88).trim();
  return BankLine(
    position: position,
    bookingDate: booked,
    valueDate: value.isEmpty ? booked : _day(value, at),
    amountCents: amount,
    currency: currency,
    // the bank's entry number on its booking day: its identity of the movement
    transactionId: entry.isEmpty ? '' : '${isoDay(booked)}/$entry',
    endToEndId: r.substring(104, 120).trim(),
  );
}

/// [l] with its label (the 04's, then each 05's) split by the country's prefixes, kept whole as the remittance.
BankLine _labelled(BankLine l, List<String> parts, String country) {
  final label = parts.where((p) => p.isNotEmpty).join(' ');
  final split = splitBankLabel(label, country);
  return BankLine(
    position: l.position,
    bookingDate: l.bookingDate,
    valueDate: l.valueDate,
    amountCents: l.amountCents,
    currency: l.currency,
    transactionId: l.transactionId,
    counterpartyName: split?.counterparty ?? label,
    endToEndId: l.endToEndId,
    remittance: label,
    kind: split?.kind,
  );
}

DateTime _day(String ddmmyy, int at) {
  final m = RegExp(r'^(\d{2})(\d{2})(\d{2})$').firstMatch(ddmmyy);
  if (m == null) {
    throw BankFileException(BankFileProblem.badDate, line: at, detail: ddmmyy);
  }
  return bankDay(
    2000 + int.parse(m.group(3)!),
    int.parse(m.group(2)!),
    int.parse(m.group(1)!),
    line: at,
  );
}

/// 13 digits and a last character carrying the last digit and the sign, with [decimals] decimals, in minor units of
/// [currency].
int _amount(String field, int decimals, String currency, int at) {
  BankFileException bad() =>
      BankFileException(BankFileProblem.badAmount, line: at, detail: field);
  final digits = field.substring(0, 13);
  if (!RegExp(r'^\d{13}$').hasMatch(digits)) throw bad();
  final last = field.substring(13);
  const positive = '{ABCDEFGHI';
  const negative = '}JKLMNOPQR';
  final int digit;
  final bool minus;
  if (positive.contains(last)) {
    digit = positive.indexOf(last);
    minus = false;
  } else if (negative.contains(last)) {
    digit = negative.indexOf(last);
    minus = true;
  } else {
    throw bad();
  }
  final all = '$digits$digit';
  final whole = all.substring(0, all.length - decimals);
  final cents = decimals == 0 ? '' : all.substring(all.length - decimals);
  final text =
      '${minus ? '-' : ''}${int.parse(whole)}${cents.isEmpty ? '' : '.$cents'}';
  return bankAmount(text, currency, line: at);
}
