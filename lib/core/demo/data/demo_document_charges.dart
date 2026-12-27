// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery charges of the Demo's quotes and orders, by the server's rules for the simple case: goods that are
// delivered, at one VAT rate. A save drops the charges that came by themselves and makes them anew, and refuses a typed
// charge where the charges are stopped.
//
// A charge that follows goods of several rates is split by the server alone: here it stays one line, at the rate of the
// first of them. A second split would be a second tax engine.
import '../../ids/request_id.dart';
import 'demo_line_prices.dart' show demoAmountText;
import 'demo_orders_domain.dart';
import 'quotes/demo_frozen_line.dart';
import 'quotes/demo_quotes_domain.dart';

/// A quote or an order whose draft is saved: its customer, the header the save leaves, and the lines the draft had.
typedef DemoChargedDocument = ({
  String workspaceId,
  String subjectId,
  Map<String, Object?> header,
  List<StandaloneLine> stored,
});

/// The rules of the delivery charges, for the documents of one Demo space.
class DemoDocumentCharges {
  const DemoDocumentCharges({required this.on, required this.codes, required this.heldFor});

  /// Whether the space has the function on.
  final bool Function() on;

  /// The kinds of charge the space keeps.
  final Future<List<ChargeCode>> Function(String workspaceId) codes;

  /// Whether a customer bears charges, as its own word, its group's or the business's says.
  final PartialDelivery Function(String workspaceId, String subjectId) heldFor;

  /// What a save of [document] with the lines [sent] is refused for, in the server's words: each charge a person typed
  /// where none may stand, by its place in what was sent and the level that says so. Empty when nothing is.
  List<String> refused(DemoChargedDocument document, List<StandaloneLine> sent) {
    final lines = _known(document, sent);
    final source = on() ? _stoppedBy(document, _plain(lines))?.wire : 'feature';
    return [
      if (source != null)
        for (final (i, line) in lines.indexed)
          if (line.charge?.auto == false) 'line_${i + 1}_${DocumentCharge.key}:$source',
    ];
  }

  /// The lines a save of [document] keeps of [sent], priced already and accepted by [refused]: the charges that came by
  /// themselves are made anew, after the other lines, at the amounts their codes have in the business's [currency].
  Future<List<StandaloneLine>> kept(
    DemoChargedDocument document,
    List<StandaloneLine> sent, {
    required String currency,
  }) async {
    var lines = [for (final l in _known(document, sent)) if (l.charge?.auto != true) l];
    // the codes are asked for only where a line is a charge: a document without one is saved without them
    if (lines.any((l) => l.charge != null)) {
      final known = await codes(document.workspaceId);
      lines = [for (final l in lines) _chosen(l, known)];
    }
    if (!on()) return _plain(lines);
    final header = document.header;
    final goods = _bearing(_plain(lines));
    if (header[DocumentHandover.modeKey] != DeliveryMode.delivered.wire ||
        !goods.any((l) => l.suppliesGoods) ||
        // an amount is kept in the business's currency, so a document in another one gets none
        (header['currency'] ?? currency) != currency ||
        _stoppedBy(document, _plain(lines)) != null) {
      return lines;
    }
    final net = demoFrozenTotal([for (final l in goods) demoFrozenLine(l, vatPercent: 0, currency: currency)]);
    final declined = DocumentCharge.declinedOf(header[DocumentCharge.declinedKey]) ?? const <String>[];
    final out = [...lines];
    for (final code in await codes(document.workspaceId)) {
      if (!code.active || !code.auto || declined.any((c) => _same(c, code.code))) continue;
      if (code.freeFromMinor case final free? when net >= free) continue;
      final had = document.stored.where((l) => l.charge?.auto == true && _same(l.charge!.code, code.code)).firstOrNull;
      out.add(_made(code, had: had, lines: out, rate: goods.first.vatRateId, currency: currency));
    }
    return out;
  }

  /// The [line] with what its code among [codes] says it goes with, whatever was sent; one that is no charge stays as it is.
  static StandaloneLine _chosen(StandaloneLine line, List<ChargeCode> codes) {
    final charge = line.charge;
    final code = charge == null ? null : codes.where((c) => _same(c.code, charge.code)).firstOrNull;
    if (charge == null || code == null) return line;
    return line.withCharge(
      DocumentCharge(code: charge.code, auto: charge.auto, group: charge.group, goesWith: code.lineGoesWith),
    );
  }

  /// The charge [code] makes by itself: the line it [had] before keeps its identity, its group and its number, but one of
  /// [lines] that took the number meanwhile keeps it. It is taxed at the code's own rate, else at the [rate] of the goods.
  StandaloneLine _made(
    ChargeCode code, {
    required StandaloneLine? had,
    required List<StandaloneLine> lines,
    required String? rate,
    required String currency,
  }) {
    final taken = {for (final l in lines) ?lineNumberValue(l.lineNo)};
    final own = lineNumberValue(had?.lineNo);
    return demoChargeLine(
      code,
      currency: currency,
      group: had?.charge?.group ?? newRequestId(),
      vatRateId: code.vatRateId ?? rate,
    ).withLineId(had?.lineId).withLineNo(own == null || taken.contains(own) ? _numberAfter(lines) : had?.lineNo);
  }

  /// The number of a line after [lines]; null while one of them has none, or no number is left after them.
  static String? _numberAfter(List<StandaloneLine> lines) {
    final numbers = [for (final l in lines) ?l.lineNo];
    if (numbers.isEmpty || numbers.length < lines.length) return null;
    final placed = insertLineNumber(
      [for (final i in lineNumberOrder(numbers)) numbers[i]],
      numbers.length,
      step: lineNumberStep(null),
    );
    return placed == null || placed.renumbered.isNotEmpty ? null : placed.numbers.last;
  }

  /// The level that stops the charges of [document], whose lines that are no charge are [plain]; null: none does.
  SalesPolicySource? _stoppedBy(DemoChargedDocument document, List<StandaloneLine> plain) {
    final held = heldFor(document.workspaceId, document.subjectId).under(
      SalesPolicySource.order,
      own: SalesPolicies.fromJson(document.header[SalesPolicies.key]).deliveryCharges,
    );
    if (!held.allowed) return held.source;
    // every line a charge could go with says no for itself
    return plain.isNotEmpty && _bearing(plain).isEmpty ? SalesPolicySource.line : null;
  }

  /// The lines of [plain] a charge goes with: the goods, else every line, less those that say no for themselves.
  List<StandaloneLine> _bearing(List<StandaloneLine> plain) {
    final goods = plain.any((l) => l.suppliesGoods);
    return [for (final l in plain) if ((l.suppliesGoods || !goods) && l.policies.deliveryCharges != false) l];
  }

  /// The [lines] that are no charge.
  List<StandaloneLine> _plain(List<StandaloneLine> lines) => [for (final l in lines) if (l.charge == null) l];

  /// The lines [sent], where one sent without its charge is what the draft of [document] keeps it as.
  List<StandaloneLine> _known(DemoChargedDocument document, List<StandaloneLine> sent) {
    final had = {for (final l in document.stored) if (l.charge != null) ?l.lineId: l};
    return [for (final l in sent) if (l.charge == null) had[l.lineId] ?? l else l];
  }

  /// The server reads a code without regard to capitals.
  static bool _same(String a, String b) => a.toLowerCase() == b.toLowerCase();
}

/// The [lines] of an order that hold what was delivered, with each charge that follows the goods shared again over them. It keeps
/// the amount agreed, and it is one line here: where no goods left have its rate, it takes the rate of the first of them. A charge
/// with a rate of its own stays as it is, and no charge comes or goes.
List<StandaloneLine> demoChargesReshared(List<StandaloneLine> lines) {
  final goods = [for (final l in lines) if (l.suppliesGoods) l];
  final bearing = [for (final l in goods) if (l.policies.deliveryCharges != false) l];
  // where every line that was delivered stops the charges for itself, the charge agreed still goes with those goods
  final rates = [for (final l in bearing.isEmpty ? goods : bearing) l.vatRateId];
  return [
    for (final l in lines)
      if (l.charge == null || l.charge!.goesWith != null || rates.isEmpty || rates.contains(l.vatRateId))
        l
      else
        l.copyWith(vatRateId: () => rates.first),
  ];
}

/// The line a charge of [code] is when it comes by itself: one unit at the amount of the code, held together by [group].
StandaloneLine demoChargeLine(ChargeCode code, {required String currency, required String group, String? vatRateId}) =>
    StandaloneLine(
      description: code.label,
      quantity: '1',
      unitCode: lineUnitFlatRate,
      unitLabel: lineUnitFlatRate,
      unEceCode: lineUnitFlatRateUnEce,
      unitPrice: demoAmountText(code.amountMinor ?? 0, currency: currency),
      vatRateId: vatRateId,
      price: LinePrice.none,
      charge: DocumentCharge(code: code.code, auto: true, group: group, goesWith: code.lineGoesWith),
    );
