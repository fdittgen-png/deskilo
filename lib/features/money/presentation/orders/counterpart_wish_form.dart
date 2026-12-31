// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands in the form for a change the buyer asks for: the lines of the order as they are typed, what is wrong with
// them, and what is sent. It names no price: prices come from the seller.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/counterpart.dart';
import '../../domain/purchase_match.dart' show orderQuantityOf;
import '../../domain/purchase_order.dart';
import '../widgets/purchase_labels.dart';

/// One line of the form, under the number [key] its fields keep while other lines come and go.
class CounterpartWishLine {
  /// The line [own] of the order, with what [arrived] of it, or a new one without it.
  CounterpartWishLine(this.key, {this.own, this.lineNo, ExactQuantity? arrived, this.stays = false})
    : arrived = arrived ?? ExactQuantity.zero;

  final int key;

  /// The line as the order states it; null for one that is added.
  final CounterpartLine? own;

  /// The number of the line on the order, by which the server names it; null for one that is added.
  final int? lineNo;

  /// What was received or refused at the door: less than that cannot be ordered any more.
  final ExactQuantity arrived;

  /// The unit picked for a new line; empty for none.
  String unit = '';

  /// Whether the person took the line out of the order.
  bool removed = false;

  /// Whether something of the line came, so that it stays in the order.
  final bool stays;
}

/// The lines and the day being typed for one order.
class CounterpartWishForm {
  /// Starts from the [purchase] as it stands and from what [sync] says is asked already; [format] writes the numbers.
  CounterpartWishForm(PurchaseOrder purchase, CounterpartSync sync, this.format)
    : _mine = sync.mine.terms!,
      wantedOn = sync.mine.terms!.wantedOn {
    for (final (i, own) in _mine.lines.indexed) {
      final line = purchase.lines[i];
      _put(
        CounterpartWishLine(_next++, own: own, lineNo: line.lineNo, arrived: line.receivedQuantity + line.refusedForGood, stays: line.receivedQuantity + line.rejectedQuantity > ExactQuantity.zero),
        own.quantity,
      );
    }
    final waits = sync.asks.where((a) => a.side == CounterpartSide.buyer).firstOrNull;
    replaces = waits != null;
    if (waits?.terms case final asked?) _startFrom(asked);
  }

  final AppFormat format;
  final CounterpartTerms _mine;
  final List<CounterpartWishLine> lines = [];
  final FormControllers fields = FormControllers();
  int _next = 0;

  /// Whether an earlier change of this side still waits: what is sent now takes its place.
  late final bool replaces;
  DateTime? wantedOn;
  DateInputProblem? dayProblem;

  /// The words the server refused a line with, by the field of that line.
  FieldErrors refused = const {};

  /// The most lines the server takes.
  static const int _linesMax = 100;

  /// Whether another line can be added.
  bool get takesMore => _kept.length < _linesMax;

  /// The lines that stay in the order or come to it.
  Iterable<CounterpartWishLine> get _kept => lines.where((l) => !l.removed);

  /// Puts [line] at the end, with [quantity] typed.
  void _put(CounterpartWishLine line, num quantity) {
    lines.add(line);
    fields[quantityField(line)].text = format.quantity(orderQuantityOf(quantity), grouped: false);
  }

  /// Types what the change that waits asks for, so that nothing of it is lost when another one takes its place.
  void _startFrom(CounterpartTerms asked) {
    wantedOn = asked.wantedOn;
    final own = {for (final l in lines) l.own!.id: l};
    final named = <String>{};
    for (final l in counterpartOnOwnLines(asked).lines) {
      if (own[l.id] case final line?) {
        named.add(l.id);
        fields[quantityField(line)].text = format.quantity(orderQuantityOf(l.quantity), grouped: false);
      } else {
        final line = CounterpartWishLine(_next++)..unit = l.unitCode;
        _put(line, l.quantity);
        fields[wordsField(line)].text = l.description;
      }
    }
    for (final MapEntry(:key, :value) in own.entries) {
      value.removed = !named.contains(key) && !value.stays;
    }
  }

  /// The field of the quantity of [line].
  static String quantityField(CounterpartWishLine line) => 'qty-${line.key}';

  /// The field of the words of a new [line].
  static String wordsField(CounterpartWishLine line) => 'desc-${line.key}';

  /// Adds an empty line at the end.
  void add() => lines.add(CounterpartWishLine(_next++));

  /// Takes [line] out: one of the order is still shown and can be kept after all, a new one is gone.
  void remove(CounterpartWishLine line) {
    if (line.own == null) {
      lines.remove(line);
    } else {
      line.removed = true;
    }
  }

  /// What is typed as the quantity of [line]; null for no number.
  double? _quantityOf(CounterpartWishLine line) =>
      parseDecimalInput(fields.text(quantityField(line)), grouping: false)?.toDouble();

  /// What is sent: a line of the order by its id, a new one by its words.
  List<CounterpartWish> get wishes => [
    for (final l in _kept)
      (
        id: l.own?.id,
        quantity: _quantityOf(l) ?? 0,
        description: l.own == null ? fields.text(wordsField(l)) : '',
        unit: l.own == null ? l.unit : '',
        articleCode: '',
      ),
  ];

  /// Whether nothing is asked otherwise than the order says.
  bool get same =>
      wantedOn == _mine.wantedOn &&
      lines.every((l) => l.own != null && !l.removed && _quantityOf(l) == l.own!.quantity.toDouble());

  /// Each problem under its field.
  FieldErrors errors(AppLocalizations l10n) {
    refused = const {};
    return {
      for (final l in _kept) ...{
        if (l.own == null && fields.text(wordsField(l)).isEmpty) wordsField(l): l10n.purchaseOrderNeedsDescription,
        quantityField(l): ?_quantityProblem(l10n, l),
      },
      if (dayProblem case final problem?) dayField: dateInputProblemText(l10n, problem),
    };
  }

  /// The field of the wanted day.
  static const String dayField = 'day';

  /// What is wrong with the quantity of [line]; null when it can be asked.
  String? _quantityProblem(AppLocalizations l10n, CounterpartWishLine line) {
    final typed = _quantityOf(line) ?? 0;
    // the order's own rules for a quantity; the words and the price of the line are not looked at here
    final problems = PurchaseOrderDraft(
      supplierId: 'x',
      lines: [PurchaseOrderLineDraft(quantity: typed, unitPriceCents: 0, description: 'x')],
    ).problems;
    if (problems.contains(PurchaseOrderProblem.lineQuantity)) return l10n.purchaseOrderNeedsQuantity;
    if (problems.contains(PurchaseOrderProblem.lineQuantityDecimals)) return l10n.purchaseOrderQuantityDecimals;
    return orderQuantityOf(typed) < line.arrived
        ? l10n.counterpartWishArrivedMore(purchaseQuantityInUnit(l10n, format, line.arrived, line.own?.unit ?? ''))
        : null;
  }

  /// Why the form as a whole asks for nothing the server would take; null when it does.
  String? problem(AppLocalizations l10n) {
    if (_kept.isEmpty) return l10n.counterpartWishNoLines;
    // with a change waiting, the order as it stands takes that change back
    return same && !replaces ? l10n.counterpartWishNothing : null;
  }

  /// Keeps the [words] of a refusal at the line that [details] names; none where it names no line of this order.
  void refuse(String? details, String words) {
    final no = int.tryParse(RegExp(r'^line_(\d+)_(?:received|billed)').firstMatch(details ?? '')?.group(1) ?? '');
    final line = no == null ? null : lines.where((l) => l.lineNo == no).firstOrNull;
    refused = line == null ? const {} : {quantityField(line): words};
  }

  /// Lets the fields go.
  void dispose() => fields.dispose();
}
