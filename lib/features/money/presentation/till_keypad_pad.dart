// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4448 -- the numeric keypad of a till that has one, as it feeds a field. A hardware scanner types into the scan field and the keypad
// beside the keys types into the field in focus; a field that opens over the till (a weight, a price, the cash handed over) takes its own
// copy of the pad, because the window it is in covers the keypad of the layout. The number is typed as the reader writes it (the locale's
// decimal mark, at most six decimals); a barcode takes digits only.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_spacing.dart';
import '../domain/till_keypad.dart';

/// A field the keypad types into: its text, and whether it holds a decimal number (a quantity, a price) or only digits (a barcode).
class TillKeypadTarget {
  const TillKeypadTarget(this.controller, {this.decimal = true});

  final TextEditingController controller;
  final bool decimal;

  /// Types [key] (a digit, or the decimal mark) at the end of the field.
  void type(String key, {required String separator}) {
    final text = controller.text;
    final next = decimal ? TillKeypadEntry(text).type(key, separator: separator).text : (key.length == 1 && RegExp('[0-9]').hasMatch(key) ? '$text$key' : text);
    controller.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
  }

  /// Takes the last character away.
  void back() {
    final text = controller.text;
    if (text.isEmpty) return;
    final next = text.substring(0, text.length - 1);
    controller.value = TextEditingValue(text: next, selection: TextSelection.collapsed(offset: next.length));
  }
}

/// The field in focus on the till screen that the keypad of the layout types into; null: the quantity of the next key.
final tillKeypadTargetProvider = Provider<ValueNotifier<TillKeypadTarget?>>((ref) {
  final target = ValueNotifier<TillKeypadTarget?>(null);
  ref.onDispose(target.dispose);
  return target;
});

/// The decimal mark of the layout's keypad when the till on screen has one, else null: a window over the till then offers the pad too.
final tillKeypadSeparatorProvider = Provider<ValueNotifier<String?>>((ref) {
  final separator = ValueNotifier<String?>(null);
  ref.onDispose(separator.dispose);
  return separator;
});

/// The pad of a window over the till, typing into [target]; none (shrinks away) where the till has no keypad.
class TillKeypadPad extends StatelessWidget {
  const TillKeypadPad({super.key, required this.target});

  final TillKeypadTarget target;

  @override
  Widget build(BuildContext context) {
    final separator = ProviderScope.containerOf(context).read(tillKeypadSeparatorProvider).value;
    if (separator == null) return const SizedBox.shrink();
    return ExcludeFocus(
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm),
        child: Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final d in ['7', '8', '9', '4', '5', '6', '1', '2', '3', if (target.decimal) separator else '', '0'])
              if (d.isNotEmpty) SizedBox(width: 56, height: 48, child: OutlinedButton(key: ValueKey('till-pad-$d'), onPressed: () => target.type(d, separator: separator), child: Text(d))),
            SizedBox(width: 56, height: 48, child: IconButton(key: const ValueKey('till-pad-back'), tooltip: MaterialLocalizations.of(context).deleteButtonTooltip, onPressed: target.back, icon: const Icon(Icons.backspace_outlined))),
          ],
        ),
      ),
    );
  }
}
