// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the tools a till layout places beside the keys: the numeric keypad, whose typed quantity goes with the next
// item key (or onto the selected line with Quantity ×) or types into the field in focus, and the calculator, whose result goes onto the
// selected line as its quantity, or as its price for a member with the price-override right (the dialog asks the reason). Both are exact
// (till_keypad.dart).
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/till_keypad.dart';
import '../till_keypad_pad.dart';

/// The height of the line that shows what is typed or counted.
const double _shownHeight = 36;

const _digits = ['7', '8', '9', '4', '5', '6', '1', '2', '3'];

/// A grid of buttons laid out [columns] wide that fills its cell.
Widget _pad(List<Widget> buttons, {int columns = 3}) => LayoutBuilder(
  builder: (context, box) {
    final rows = (buttons.length / columns).ceil();
    return GridView.count(
      crossAxisCount: columns,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: AppSpacing.xs,
      crossAxisSpacing: AppSpacing.xs,
      childAspectRatio: (box.maxWidth / columns) / ((box.maxHeight - 40) / rows).clamp(1, double.infinity),
      children: buttons,
    );
  },
);

class TillKeypadTool extends StatelessWidget {
  const TillKeypadTool({super.key, required this.typed, required this.separator, required this.target});

  final ValueNotifier<TillKeypadEntry> typed;

  /// The field in focus the keypad types into (the scan field's barcode); none: the quantity of the next key.
  final ValueNotifier<TillKeypadTarget?> target;

  /// The reader's decimal mark: a comma in French, a point in English.
  final String separator;

  @override
  Widget build(BuildContext context) => Card(
    // the keys never take the focus: the field the keypad types into keeps it
    child: ExcludeFocus(
      child: Padding(
        padding: AppSpacing.xsAll,
        child: ListenableBuilder(
          listenable: Listenable.merge([typed, target]),
          builder: (context, _) {
            final entry = typed.value;
            final field = target.value;
            return Column(
              children: [
                SizedBox(
                  height: _shownHeight,
                  child: Center(
                    child: field == null
                        ? Text(entry.text, key: const ValueKey('till-keypad-shown'), style: Theme.of(context).textTheme.titleLarge)
                        : ListenableBuilder(listenable: field.controller, builder: (context, _) => Text(field.controller.text, key: const ValueKey('till-keypad-shown'), style: Theme.of(context).textTheme.titleLarge)),
                  ),
                ),
                Expanded(
                  child: _pad([
                    for (final d in [..._digits, if (field?.decimal ?? true) separator else '', '0'])
                      if (d.isEmpty)
                        const SizedBox.shrink()
                      else
                        OutlinedButton(key: ValueKey('till-keypad-$d'), onPressed: () => field == null ? typed.value = entry.type(d, separator: separator) : field.type(d, separator: separator), child: Text(d)),
                    IconButton(key: const ValueKey('till-keypad-back'), tooltip: MaterialLocalizations.of(context).deleteButtonTooltip, onPressed: () => field == null ? typed.value = entry.back() : field.back(), icon: const Icon(Icons.backspace_outlined)),
                  ]),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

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
    return Card(
      child: Padding(
        padding: AppSpacing.xsAll,
        child: Column(
          children: [
            SizedBox(height: _shownHeight, child: Center(child: Text(text, key: const ValueKey('till-calc-shown'), style: Theme.of(context).textTheme.titleLarge))),
            Expanded(
              child: _pad(columns: 4, [
                for (final d in [..._digits, '.', '0'])
                  OutlinedButton(key: ValueKey('till-calc-$d'), onPressed: () => setState(() => _entry = _entry.type(d, separator: '.')), child: Text(d)),
                for (final e in _ops.entries)
                  FilledButton.tonal(key: ValueKey('till-calc-${e.key.name}'), onPressed: () => _apply(e.key), child: Text(e.value)),
                FilledButton(key: const ValueKey('till-calc-equals'), onPressed: () => _apply(null), child: const Icon(Icons.drag_handle)),
              ]),
            ),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    key: const ValueKey('till-calc-push'),
                    onPressed: shown == null || shown <= 0 || _failed ? null : () => widget.onQuantity(tillDecimalText(shown)),
                    child: _OneLine(l10n.tillLayoutCalcPush),
                  ),
                ),
                if (widget.onAmount case final amount?) ...[
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: FilledButton.tonal(
                      key: const ValueKey('till-calc-price'),
                      onPressed: shown == null || shown < 0 || _failed ? null : () => amount(tillDecimalText(shown)),
                      child: _OneLine(l10n.tillLayoutCalcPrice),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// #4448 -- a calculator button's label in a phone's narrow cell: one line, never wrapped (a second line pushed the tool
/// past its cell). It is cut with an ellipsis at the reader's own text size, never shrunk, and its whole words are its
/// tooltip and its semantics label.
class _OneLine extends StatelessWidget {
  const _OneLine(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Tooltip(
        message: label,
        excludeFromSemantics: true,
        child: Semantics(
          label: label,
          excludeSemantics: true,
          child: Text(label, maxLines: 1, softWrap: false, overflow: TextOverflow.ellipsis),
        ),
      );
}
