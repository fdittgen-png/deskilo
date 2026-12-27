// SPDX-License-Identifier: AGPL-3.0-or-later

/// #2585 — the strict decoder of `preview_invoice`'s answer.
///
/// The server emits `{lines: [{kind, label, quantity, amount_cents}],
/// total_cents}`. An absent `lines` used to read as an empty invoice, an
/// absent total as 0, and a fractional minor amount was truncated by
/// `toInt()`: a malformed answer rendered as a plausible zero invoice. Here
/// every required field must be present and exact; anything else is a
/// [JsonShapeException] naming the field. A present empty list and a total
/// of 0 are valid; a negative amount (a credit) is valid.
library;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/invoice_queries.dart' show InvoicePreview, LeftMonth, MonthPreviews;

const _context = 'preview_invoice';

/// The largest integer a JSON number carries without losing a unit
/// (2^53 - 1, also the web `int` limit).
const _maxSafeInt = 9007199254740991;

/// [value] as the exact whole number of minor units (or pieces) it
/// states; a missing, fractional, non-numeric or unsafe-sized value is a
/// shape error.
int _exactWholeNumber(Object? value, {required String key, String context = _context}) {
  if (value is int && value.abs() <= _maxSafeInt) return value;
  if (value is double &&
      value.isFinite &&
      value == value.truncateToDouble() &&
      value.abs() <= _maxSafeInt) {
    return value.toInt();
  }
  throw JsonShapeException(context, key, 'whole number', _describe(value));
}

String _describe(Object? value) =>
    value == null ? 'null' : '${value.runtimeType} $value';

/// Decodes the raw answer of `preview_invoice`.
({List<InvoiceLine> lines, int totalCents}) decodeInvoicePreview(Object? raw) {
  final reader = JsonReader.of(raw, context: _context);
  final rawLines = reader.raw('lines');
  if (rawLines is! List) {
    throw JsonShapeException(
      _context,
      'lines',
      'List',
      rawLines == null ? 'null' : rawLines.runtimeType.toString(),
    );
  }
  final lines = <InvoiceLine>[
    for (final item in rawLines) _decodeLine(JsonReader.of(item, context: '$_context.lines')),
  ];
  return (
    lines: List.unmodifiable(lines),
    totalCents: _exactWholeNumber(reader.raw('total_cents'), key: 'total_cents'),
  );
}

/// Decodes the raw answer of `preview_invoices_v1`. A person the server could not compute, or whose bill has a shape
/// this app cannot read, is in `failed` and leaves the others readable; an answer whose list or a person in it cannot
/// be read at all is a [JsonShapeException], since nobody could say who is missing from it.
MonthPreviews decodeMonthPreviews(Object? raw) {
  const context = 'preview_invoices_v1';
  final members = JsonReader.of(raw, context: context).raw('members');
  if (members is! List) {
    throw JsonShapeException(context, 'members', 'List', _describe(members));
  }
  final bills = <String, InvoicePreview>{};
  final failed = <String>{};
  for (final item in members) {
    final member = JsonReader.of(item, context: '$context.members');
    final id = member.string('member_id');
    if (_billOf(member, item) case final bill?) {
      bills[id] = bill;
    } else {
      failed.add(id);
    }
  }
  // a server from before answers no "left": nobody is named, and the members are read as ever
  final answer = JsonReader.of(raw, context: context);
  final gone = answer.raw('left') == null ? const <Object?>[] : answer.requiredList('left');
  return (bills: bills, failed: failed, left: [for (final item in gone) _decodeLeft(item, '$context.left')]);
}

/// The bill of [person] in [item], null when the server could not compute it or this app cannot read it.
InvoicePreview? _billOf(JsonReader person, Object? item) {
  if (person.isTrue('failed')) return null;
  try {
    return decodeInvoicePreview(item);
  } on JsonShapeException catch (e, st) {
    TraceLogger.instance.warn('invoicing', 'a bill of the month cannot be read', error: e, stackTrace: st);
    return null;
  }
}

/// Somebody who left, as the month names them.
LeftMonth _decodeLeft(Object? item, String context) {
  final person = JsonReader.of(item, context: context);
  return (
    memberId: person.string('member_id'),
    name: person.stringOr('name'),
    until: person.dateTimeOrNull('until'),
    kind: InvoiceKind.fromWire(person.string('kind')),
    bill: _billOf(person, item),
  );
}

InvoiceLine _decodeLine(JsonReader line) => InvoiceLine(
      kind: line.string('kind'),
      // The server emits the label for every line; null for an unlabelled one.
      label: line.stringOr('label'),
      quantity: _exactWholeNumber(
        line.raw('quantity'),
        key: 'quantity',
        context: line.context,
      ),
      amountCents: _exactWholeNumber(
        line.raw('amount_cents'),
        key: 'amount_cents',
        context: line.context,
      ),
      // 0182 — invoice_lines_for emits the rate on every line. An absent or
      // non-numeric one is a malformed preview, never 0 %: the displayed VAT
      // is computed from it (#1917, #2585).
      vatPercent: line.number('vat_percent'),
    );
