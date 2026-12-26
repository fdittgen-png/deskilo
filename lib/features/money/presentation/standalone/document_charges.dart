// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery charges of a quote or an order while it is composed. They are lines of the document for the server, and one
// row per charge for a person: the parts at several VAT rates stand together. Nothing is split, taxed or added up into a
// document total here; the save does that.
import 'package:flutter/widgets.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/ids/request_id.dart';
import '../../domain/charge_code.dart';
import '../../domain/document_charge.dart';
import '../../domain/line_numbering.dart';
import '../../domain/line_unit.dart';
import '../../domain/standalone_line.dart';

/// One charge as a row: its parts (one line per VAT rate) and, for a typed one, the field of its amount.
class DocumentChargeRow {
  DocumentChargeRow(this.parts) : amount = TextEditingController(text: _single(parts)), _shown = _single(parts);

  final List<StandaloneLine> parts;

  /// The amount as typed. While nobody changed it, the parts stand as the server shared them.
  final TextEditingController amount;

  /// What the field shows for the parts as read.
  String _shown;

  /// What the server named as missing from the charge, so its field is asked for.
  bool asked = false;

  DocumentCharge get charge => parts.first.charge!;
  String get label => parts.first.description;

  /// The price of a charge of one part, which the field starts with; a shared one shows its sum ([showTotal]).
  static String _single(List<StandaloneLine> parts) => parts.length == 1 ? parts.single.unitPrice : '';

  /// What the parts come to in [currency]'s minor units; null while one has no amount.
  int? totalMinorIn(String currency) {
    var total = 0;
    for (final part in parts) {
      final minor = part.unitPriceMinorIn(currency);
      if (minor == null) return null;
      total += minor;
    }
    return total;
  }

  /// Shows [text], what the parts come to in the reader's writing, unless the person changed the field.
  void showTotal(String text) {
    if (amount.text != _shown || text == _shown) return;
    amount.text = _shown = text;
  }

  /// The lines as a save sends them. A new amount goes to the first part whole and the others say nothing: the server
  /// adds the parts up and shares the sum again, and every part keeps its identity.
  List<StandaloneLine> toLines(String locale) {
    final typed = amount.text.trim();
    if (charge.auto || typed == _shown.trim()) return parts;
    final text = decimalTextFromInput(typed, locale: locale) ?? typed;
    return [
      for (final (i, part) in parts.indexed) part.copyWith(unitPrice: i == 0 ? text : '0'),
    ];
  }

  void dispose() => amount.dispose();
}

/// The charges of a document: its rows, the codes somebody removed, and those asked for again since the last save.
class DocumentCharges {
  /// Whether the business has the delivery charges on, as the page says. While it is off only [shown] is on the document.
  bool on = true;
  final List<DocumentChargeRow> rows = [];

  /// The charges a person sees and a save sends. With the function off these are the typed ones: an amount somebody
  /// typed must not disappear unseen, so it stands there until it is removed. Those that came by themselves go.
  List<DocumentChargeRow> get shown => [for (final row in rows) if (on || !row.charge.auto) row];

  /// Whether the document has a block of charges: always with the function on, else while it holds a typed one.
  bool get hasBlock => on || shown.isNotEmpty;

  /// The codes that stay away from the document; null while its header never said any.
  List<String>? declined;

  /// The automatic charges asked for again: they come with the next save.
  final Set<String> asked = {};

  /// The level a refusal named as the one that stops the charges, in the server's word; null: none was refused.
  String? refusedBy;

  /// Takes the charges out of [lines] as the rows of the block, and returns the other lines.
  List<StandaloneLine> take(List<StandaloneLine> lines) {
    dispose();
    asked.clear();
    refusedBy = null;
    final groups = <String, List<StandaloneLine>>{};
    for (final line in lines) {
      if (line.charge case final c?) (groups[c.group] ??= []).add(line);
    }
    rows.addAll([for (final parts in groups.values) DocumentChargeRow(parts)]);
    return [for (final line in lines) if (line.charge == null) line];
  }

  /// Puts a charge of [code] on the document as one a person typed, at [amountText], counted as one [unit] called
  /// [unitName].
  /// A code that otherwise comes by itself is declined with it, so that the next save does not charge it twice.
  void add(ChargeCode code, {required String amountText, required LineUnit unit, required String unitName}) {
    refusedBy = null;
    if (code.auto) _decline(code.code);
    rows.add(DocumentChargeRow([
      StandaloneLine(
        description: code.label,
        quantity: '1',
        unitCode: unit.code,
        unitLabel: unitName,
        unEceCode: unit.unEceCode ?? '',
        unitPrice: amountText,
        // shown until the save works the rate out itself; null: it follows the goods
        vatRateId: code.vatRateId,
        charge: DocumentCharge(code: code.code, auto: false, group: newRequestId()),
      ),
    ]));
  }

  /// Takes [row] off the document; one that comes by itself is declined, so that it stays away.
  void remove(DocumentChargeRow row) {
    refusedBy = null;
    if (row.charge.auto) _decline(row.charge.code);
    rows.remove(row);
    row.dispose();
  }

  /// Lets the automatic charge [code] come again with the next save.
  void askAgain(String code) {
    declined = [for (final c in declined ?? const <String>[]) if (!_same(c, code)) c];
    asked.add(code);
  }

  /// Whether the charge [code] was removed from the document.
  bool declines(String code) => declined?.any((c) => _same(c, code)) ?? false;

  /// Whether a charge of [code] stands on the document or comes with the next save.
  bool has(String code) => rows.any((row) => _same(row.charge.code, code)) || asked.any((c) => _same(c, code));

  /// The charges as a save sends them, after the lines whose numbers are [taken]: a charge gives its number up to a line
  /// that has it, and the server numbers it again.
  List<StandaloneLine> toLines(String locale, Set<int> taken) => [
    for (final row in shown)
      for (final line in row.toLines(locale))
        if (taken.contains(lineNumberValue(line.lineNo))) line.withLineNo(null) else line,
  ];

  /// The line numbers the charges have, so that a new line takes one after them.
  List<String> get numbers => [for (final row in rows) for (final part in row.parts) ?part.lineNo];

  /// The charge at [index] of the lines a save sends after the other lines; null: none stands there.
  DocumentChargeRow? rowAt(int index) => [for (final row in shown) for (final _ in row.parts) row].elementAtOrNull(index);

  void _decline(String code) {
    asked.removeWhere((c) => _same(c, code));
    if (!declines(code)) declined = [...?declined, code];
  }

  /// The server reads a code without regard to capitals.
  static bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();

  void dispose() {
    for (final row in rows) {
      row.dispose();
    }
    rows.clear();
  }
}
