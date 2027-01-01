// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:meta/meta.dart';

import '../../../core/text/csv.dart';
import 'accountant_till_lines.dart';
import 'billing_rules.dart';

/// A plain, self-describing CSV of the period's invoices and settlements
/// (#669) — for the ten supported countries that mandate no particular
/// file, and for any accountant who would rather read one than import
/// one.
///
/// **Honest by construction.** DesKilo defines this format, so it claims
/// nothing: no authority recognises it, no importer expects a fixed
/// column order, and nothing here has to be true to a spec written
/// somewhere else. That is why it can carry the one thing the national
/// formats cannot — the invoice's own numbers, unmapped, with no chart
/// of accounts invented to hold them.
///
/// It is a companion to the mapped exports rather than a lesser version
/// of them. DATEV and Sage answer "post this"; this answers "show me
/// what you charged and what you were paid", which is the question an
/// accountant actually opens with.
///
/// Every column is named in full and the amounts are decimal with a
/// point — this file is read by a human and by a spreadsheet, and both
/// are forgiving of length and unforgiving of ambiguity.

/// #1640 — bumped when a column, the encoding or the text policy
/// changes; the handoff report quotes it.
/// #2378 — 3: the `tax_components` column, and one column per tax key
/// of the period in place of the fixed GST/HST, QST and PST columns.
const int accountantCsvFormatVersion = 3;

/// #1640 — the longest text a cell carries; longer is cut with an
/// ellipsis, so a pasted essay cannot turn one row into a page.
@visibleForTesting
const int accountantCsvMaxText = 1000;

/// #1640 — the spreadsheet-safe text policy (OWASP "CSV injection"),
/// shared by every CSV writer since #2385: see [csvCell]. Numbers never
/// pass through here: a credit note's `-12.00` stays a number. The
/// stored value is untouched; only this export's text changes.
/// #4501 -- an amount in its document's currency; a currency the reference does not hold has no digits, so its amounts
/// stay empty (the hand-off's preflight blocks the file and names the document).
String _amountText(int minor, String currency) => Currencies.isKnown(currency) ? minorToText(minor, currency) : '';

String _accountantCsvText(String? value) =>
    csvCell(value, maxLength: accountantCsvMaxText);

/// #1640 — a preamble line is ONE cell starting with `#`: nothing in the
/// workspace name may end it (a delimiter, a quote, a line break) and so
/// open a second cell that a spreadsheet would evaluate.
String _inertPreamble(String value) =>
    value.replaceAll(RegExp(r'[\x00-\x1F\x7F,;"]+'), ' ').trim();

/// #1640 — the gross a row states. An invoice states what it charges
/// (its positive lines, before the month's payments are netted off); a
/// credit note gives money back, so it states the sum of its lines,
/// negative, beside its negative net and VAT rather than a 0.00 that
/// contradicts them.
int accountantGrossCents(Invoice invoice) => invoice.isCreditNote
    ? invoice.lines.fold(0, (sum, line) => sum + line.amountCents)
    : invoice.chargesCents;


/// #2378 — the key of one tax a total is made of, which names its column:
/// the scheme of a Canadian tax (`GST`, `HST`, `QST`, `PST`), the level of
/// a US sales tax (`state_tax`, every other level `local_tax`), and for a
/// total stored without components, `VAT` and its rate (`VAT 20`).
@visibleForTesting
String accountantTaxKey(InvoiceVatTotal total, [VatComponent? component]) {
  final key = switch (component) {
    null => 'VAT ${_rateText(total.percent)}',
    VatComponent(level: '', :final scheme) => scheme,
    VatComponent(level: _stateLevel) => 'state_tax',
    _ => 'local_tax',
  };
  // A header cell is never quoted: only what a column name may hold.
  return key.replaceAll(RegExp(r'[^A-Za-z0-9_ .]'), '_');
}

/// #2362 — the level of a US sales tax levied by the state itself.
const _stateLevel = 'state';

/// #2378 — the tax of [invoice] per key, in the order the keys appear.
/// A total with no tax (zero-rated, exempt) adds no key.
Map<String, int> _taxesOf(Invoice invoice) {
  final taxes = <String, int>{};
  void add(String key, int cents) =>
      taxes.update(key, (sum) => sum + cents, ifAbsent: () => cents);
  for (final total in invoice.vatTotals) {
    if (total.components.isEmpty) {
      if (total.vatCents != 0) add(accountantTaxKey(total), total.vatCents);
      continue;
    }
    for (final c in total.components) {
      if (c.taxCents != 0) add(accountantTaxKey(total, c), c.taxCents);
    }
  }
  return taxes;
}

/// #2378 — every tax of [invoice] as frozen at issue, one object per
/// component, amounts in integer minor units. A total stored without
/// components is one object marked `"split": false`: it is not presented
/// as a breakdown it never had.
String _taxComponentsJson(Invoice invoice) => jsonEncode([
  for (final total in invoice.vatTotals)
    if (total.components.isEmpty)
      _unsplitTax(total)
    else
      for (final c in total.components)
        {
          'key': accountantTaxKey(total, c),
          'category': total.category,
          ...c.toJson(),
          if (total.jurisdiction.isNotEmpty) 'jurisdiction': total.jurisdiction,
        },
]);

/// A [total] that keeps no components, marked so.
Map<String, Object> _unsplitTax(InvoiceVatTotal total) => {
  'key': accountantTaxKey(total),
  'category': total.category,
  'percent': total.percent,
  'base_cents': total.netCents,
  'tax_cents': total.vatCents,
  'split': false,
};

/// The fixed columns, in order; the tax key columns of the period follow.
@visibleForTesting
const List<String> accountantCsvColumns = [
  'invoice_number',
  'issued_on',
  'period',
  'customer',
  'customer_id',
  'title',
  'currency',
  'net',
  'vat',
  'gross',
  'vat_rates',
  'status',
  'voided_on',
  'voided_by',
  'replaces',
  'paid',
  'paid_on',
  'payment_status',
  'payment_note',
  'tax_components',
];

/// Builds the CSV. [generatedAt] and the period bounds go in a `#`
/// preamble so the file says what it is when it turns up in an e-mail
/// three months later with no message attached.
/// A document with no currency keeps its currency cell empty (#3184): the
/// euro is never assumed, and the handoff report blocks the file on it.
/// [till] follows the documents: what the closed days of a till sold, which no document holds.
String buildAccountantCsv({
  required List<Invoice> invoices,
  required Map<String, InvoiceMatch> matches,
  required DateTime generatedAt,
  required String workspaceName,
  List<AccountantTillLine> till = const [],
}) {
  String day(DateTime? d) =>
      d == null ? '' : d.toIso8601String().split('T').first;

  // Oldest first: a ledger reads like a journal, and an accountant
  // scanning for a date wants them in order.
  // #1640 — ties broken by number, so two runs over the same documents
  // write the same bytes.
  final ordered = [...invoices]
    ..sort((a, b) {
      final byDate = a.issuedAt.compareTo(b.issuedAt);
      return byDate != 0 ? byDate : compareDocumentNumbers(a.number, b.number);
    });
  final rows = ordered.where((i) => i.kind != InvoiceKind.settlement);

  // #2378 — one column per tax key of the period, in order of appearance.
  final taxes = {for (final i in rows) i.id: _taxesOf(i)};
  final taxKeys = <String>{
    for (final t in taxes.values) ...t.keys,
    for (final l in till)
      if (l.vatCents != 0) accountantTaxKey(_tillTotal(l)),
  };
  final columns = [...accountantCsvColumns, ...taxKeys];

  final buffer = StringBuffer()
    ..writeln('# DesKilo accounting export — ${_inertPreamble(workspaceName)}')
    ..writeln('# generated ${generatedAt.toIso8601String()}')
    // #1640 — the rows actually written, not the documents loaded.
    ..writeln('# ${rows.length} invoice(s); amounts in the '
        'invoice currency, VAT-exclusive net and tax shown separately')
    // Said plainly, because the honesty of this file is its whole value:
    // an accountant must not mistake it for a mapped journal.
    ..writeln('# NOT a journal: no account numbers, no double entry. '
        'These are the documents as issued.')
    ..write(till.isEmpty
        ? ''
        : '# ${till.length} line(s) of the till: a closed day or a correction at one rate; '
              'an invoice paid at the till is in the invoices only\n')
    ..writeln(columns.join(','));

  for (final invoice in rows) {
    final match = matches[invoice.id];
    // Voided invoices STAY in the file. They happened, they carry a
    // number that will otherwise look like a gap in the sequence, and a
    // gap is the first thing an inspector asks about. Their value is
    // shown as issued and their voided_on says what became of them.
    // #831 — a settlement regroups invoices already on this list, so
    // [rows] leaves it out.
    buffer.writeln([
      _accountantCsvText(invoice.number),
      day(invoice.issuedAt),
      _accountantCsvText(invoice.period),
      _accountantCsvText(invoice.memberName),
      _accountantCsvText(invoice.memberId),
      _accountantCsvText(invoice.title),
      _accountantCsvText(invoice.currency),
      // #1077 — the document's own currency decides the grain.
      _amountText(invoice.netCents, invoice.currency),
      _amountText(invoice.vatCents, invoice.currency),
      _amountText(accountantGrossCents(invoice), invoice.currency),
      // Which rates, so a reader can see at a glance that a period mixes
      // them — the single most common surprise in a coworking ledger.
      _accountantCsvText([
        for (final total in invoice.vatTotals)
          // #2361 — a Canadian rate is the taxes it is made of.
          if (total.components.isNotEmpty)
            total.components.map((c) => '${c.scheme} ${_rateText(c.percent)}%').join(' + ')
          else
            _percentText(total.percent),
      ].join(' ')),
      if (invoice.isVoided) 'voided' else 'issued',
      day(invoice.voidedAt),
      _accountantCsvText(invoice.voidedByName),
      _accountantCsvText(invoice.replacesNumber),
      if (match == null) '' else _amountText(match.paidCents, invoice.currency),
      if (match == null) '' else day(match.matchedAt),
      // The pending/confirmed distinction is exported rather than
      // filtered. The mapped formats drop pending settlements because
      // posting them would put unagreed money in a ledger; here there is
      // no ledger to protect, and hiding them would leave an invoice
      // looking unpaid when someone is mid-validation on it.
      _accountantCsvText(match?.status),
      _accountantCsvText(match == null ? null : _paymentNote(match, invoice.currency)),
      _accountantCsvText(_taxComponentsJson(invoice)),
      for (final key in taxKeys)
        _amountText(taxes[invoice.id]![key] ?? 0, invoice.currency),
    ].join(','));
  }
  for (final line in till) {
    buffer.writeln(_tillRow(line, day(line.day), taxKeys));
  }
  return buffer.toString();
}

/// The tax of a till's [line] as a document keeps it, for the same column names and the same breakdown.
InvoiceVatTotal _tillTotal(AccountantTillLine line) =>
    InvoiceVatTotal(
      category: line.category,
      percent: line.percent,
      grossCents: line.grossCents,
      netCents: line.netCents,
      vatCents: line.vatCents,
    );

/// The row of a till's [line] of the day written as [on], in the columns of a document. Who paid, and how, is in no line: the day
/// report of the till says it, so those cells stay empty.
String _tillRow(AccountantTillLine line, String on, Set<String> taxKeys) {
  final total = _tillTotal(line);
  final key = accountantTaxKey(total);
  final cells = {
    'invoice_number': _accountantCsvText(line.number),
    'issued_on': on,
    'period': on.substring(0, 'yyyy-MM'.length),
    'customer': _accountantCsvText(line.till),
    'title': _accountantCsvText(line.title),
    'currency': _accountantCsvText(line.currency),
    'net': _amountText(line.netCents, line.currency),
    'vat': _amountText(line.vatCents, line.currency),
    'gross': _amountText(line.grossCents, line.currency),
    'vat_rates': _accountantCsvText(_percentText(line.percent)),
    'status': accountantTillStatus,
    'tax_components': _accountantCsvText(jsonEncode([_unsplitTax(total)])),
  };
  return [
    for (final column in accountantCsvColumns) cells[column] ?? '',
    for (final k in taxKeys) _amountText(k == key ? line.vatCents : 0, line.currency),
  ].join(',');
}

/// The note of [match]; for a credit note that was paid back in parts or kept as credit it says each part after it, its
/// day, its amount and whether it was kept: the amount and the day beside it are the sum and the last day.
String _paymentNote(InvoiceMatch match, String currency) {
  final parts = match.refunds;
  if (parts.length < 2 && !parts.any((r) => r.keptAsCredit)) return match.note;
  return [
    if (match.note.isNotEmpty) match.note,
    for (final r in parts)
      '${isoDay(r.paidAt)} ${_amountText(r.amountCents, currency)}${r.keptAsCredit ? ' kept as credit' : ''}',
  ].join('; ');
}

/// 5 -> 5.00%, as the column of the rates writes it.
String _percentText(double percent) => '${percent.toStringAsFixed(2)}%';

/// 5 -> 5, 9.975 -> 9.975.
String _rateText(double value) => value == value.roundToDouble()
    ? value.toStringAsFixed(0)
    : value.toString();
