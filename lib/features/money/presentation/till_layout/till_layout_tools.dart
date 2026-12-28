// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tools a till layout places beside the keys: the numeric keypad, whose typed quantity goes with the next
// item key (or onto the selected line with Quantity ×) or types into the field in focus, and the calculator, whose result goes onto the
// selected line as its quantity, or as its price for a member with the price-override right (the dialog asks the reason). Both are exact
// (till_keypad.dart). Each is drawn in its cell or, where the cell is too small, in full size over the till.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/till_keypad.dart';
import '../../domain/till_pay_place.dart';
import '../../domain/till_tool_room.dart';
import '../till_key_face.dart';
import '../till_keypad_pad.dart';

const _digits = [
  ['7', '8', '9'],
  ['4', '5', '6'],
  ['1', '2', '3'],
];

/// A key of a tool keeps no padding at its sides: its one sign needs the whole width of a small key.
const ButtonStyle _bare = ButtonStyle(
  padding: WidgetStatePropertyAll(EdgeInsets.zero),
  minimumSize: WidgetStatePropertyAll(Size.zero),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
);

/// The keys of a tool in their [rows], which share the height; the keys of a row share its width.
Widget _pad(List<List<Widget>> rows) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (r, keys) in rows.indexed) ...[
      if (r > 0) const SizedBox(height: tillToolGap),
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (c, key) in keys.indexed) ...[if (c > 0) const SizedBox(width: tillToolGap), Expanded(child: key)],
          ],
        ),
      ),
    ],
  ],
);

/// A tool's card: what is typed ([shown]) over its keys and, where it has them, the buttons that use it. In a room that
/// is low and wide the buttons stand beside the keys.
class _ToolCard extends StatelessWidget {
  const _ToolCard({required this.shown, required this.pad, required this.rows, this.actions = const []});

  /// How many rows of keys [pad] has.
  final int rows;
  final Widget shown;
  final Widget pad;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final line = SizedBox(height: tillToolShownHeight, child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: shown)));
    return Card(
      child: Padding(
        padding: AppSpacing.xsAll,
        child: LayoutBuilder(
          builder: (context, box) {
            final window = MediaQuery.sizeOf(context);
            final phone = tillOnPhone(width: window.width, height: window.height);
            final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
            final low = box.maxHeight < tillToolStackedHeight(rows, tillToolKeySide(phone: phone), scale);
            if (actions.isNotEmpty && low && box.maxWidth >= tillToolBesideWidth(phone: phone)) {
              return Row(
                children: [
                  Expanded(flex: 3, child: pad),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    flex: 2,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [line, for (final a in actions) ...[const SizedBox(height: tillToolGap), Expanded(child: a)]],
                    ),
                  ),
                ],
              );
            }
            return Column(
              children: [
                line,
                Expanded(child: pad),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: tillToolGap),
                  SizedBox(
                    height: 48 * (scale > 1 ? scale : 1),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: tillToolGap), Expanded(child: a)]],
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

/// The numeric keypad: types into the field in focus, or the quantity of the next item.
class TillKeypadTool extends StatelessWidget {
  const TillKeypadTool({super.key, required this.typed, required this.separator, required this.target, this.onDone});

  final ValueNotifier<TillKeypadEntry> typed;

  /// The field in focus the keypad types into (the scan field's barcode); none: the quantity of the next key.
  final ValueNotifier<TillKeypadTarget?> target;

  /// The reader's decimal mark: a comma in French, a point in English.
  final String separator;

  /// Goes back to the till with what was typed, where the keypad stands over it; null in a cell.
  final VoidCallback? onDone;

  @override
  Widget build(BuildContext context) => ExcludeFocus(
    // the keys never take the focus: the field the keypad types into keeps it
    child: ListenableBuilder(
      listenable: Listenable.merge([typed, target]),
      builder: (context, _) {
        final entry = typed.value;
        final field = target.value;
        final style = Theme.of(context).textTheme.titleLarge;
        const shownKey = ValueKey('till-keypad-shown');
        Widget digit(String d) => OutlinedButton(
          key: ValueKey('till-keypad-$d'),
          style: _bare,
          onPressed: () => field == null ? typed.value = entry.type(d, separator: separator) : field.type(d, separator: separator),
          child: Text(d),
        );
        return _ToolCard(
          rows: tillKeypadKeys.rows,
          shown: field == null
              ? Text(entry.text, key: shownKey, style: style)
              : ListenableBuilder(listenable: field.controller, builder: (context, _) => Text(field.controller.text, key: shownKey, style: style)),
          pad: _pad([
            for (final row in _digits) [for (final d in row) digit(d)],
            [
              if (field?.decimal ?? true) digit(separator) else const SizedBox.shrink(),
              digit('0'),
              IconButton(key: const ValueKey('till-keypad-back'), tooltip: MaterialLocalizations.of(context).deleteButtonTooltip, onPressed: () => field == null ? typed.value = entry.back() : field.back(), icon: const Icon(Icons.backspace_outlined)),
            ],
          ]),
          actions: [
            if (onDone case final done?)
              TillWordsKey(buttonKey: const ValueKey('till-keypad-done'), words: MaterialLocalizations.of(context).okButtonLabel, onPressed: done),
          ],
        );
      },
    ),
  );
}

/// The calculator, whose result goes onto the selected line.
class TillCalculatorTool extends StatefulWidget {
  const TillCalculatorTool({super.key, required this.onQuantity, this.onAmount});

  /// The result, as a quantity for the selected line.
  final ValueChanged<String> onQuantity;

  /// The result, as the price of the selected line (the price override asks its reason); null for a member without that right.
  final ValueChanged<String>? onAmount;

  @override
  State<TillCalculatorTool> createState() => _TillCalculatorToolState();
}

const _ops = {TillCalcOp.add: '+', TillCalcOp.subtract: '−', TillCalcOp.multiply: '×', TillCalcOp.divide: '÷', TillCalcOp.percent: '%'};

class _TillCalculatorToolState extends State<TillCalculatorTool> {
  TillKeypadEntry _entry = const TillKeypadEntry();
  int? _acc;
  TillCalcOp? _op;
  bool _failed = false;

  int? get _shown => _entry.isEmpty ? _acc : tillMillionths(_entry.text);

  void _apply(TillCalcOp? next) {
    final b = tillMillionths(_entry.text);
    setState(() {
      if (_acc != null && _op != null && b != null) {
        _acc = tillCalculate(_acc!, _op!, b);
        _failed = _acc == null;
      } else if (b != null) {
        _acc = b;
      }
      _op = next;
      _entry = const TillKeypadEntry();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shown = _shown;
    final text = _failed ? '—' : (shown == null ? '' : tillDecimalText(shown));
    Widget digit(String d) => OutlinedButton(
      key: ValueKey('till-calc-$d'),
      style: _bare,
      onPressed: () => setState(() => _entry = _entry.type(d, separator: '.')),
      child: Text(d),
    );
    Widget op(TillCalcOp o) =>
        FilledButton.tonal(key: ValueKey('till-calc-${o.name}'), style: _bare, onPressed: () => _apply(o), child: Text(_ops[o]!));
    return _ToolCard(
      rows: tillCalculatorKeys.rows,
      shown: Text(text, key: const ValueKey('till-calc-shown'), style: Theme.of(context).textTheme.titleLarge),
      // as on any calculator: the digits stand in three columns, the operations beside them
      pad: _pad([
        for (final (r, o) in const [TillCalcOp.divide, TillCalcOp.multiply, TillCalcOp.subtract].indexed)
          [for (final d in _digits[r]) digit(d), op(o)],
        [digit('0'), digit('.'), op(TillCalcOp.percent), op(TillCalcOp.add)],
        [FilledButton(key: const ValueKey('till-calc-equals'), style: _bare, onPressed: () => _apply(null), child: const Icon(Icons.drag_handle))],
      ]),
      actions: [
        TillWordsKey(
          buttonKey: const ValueKey('till-calc-push'),
          words: l10n.tillLayoutCalcPush,
          onPressed: shown == null || shown <= 0 || _failed ? null : () => widget.onQuantity(tillDecimalText(shown)),
        ),
        if (widget.onAmount case final amount?)
          TillWordsKey(
            buttonKey: const ValueKey('till-calc-price'),
            look: TillWordsLook.tonal,
            words: l10n.tillLayoutCalcPrice,
            onPressed: shown == null || shown < 0 || _failed ? null : () => amount(tillDecimalText(shown)),
          ),
      ],
    );
  }
}
