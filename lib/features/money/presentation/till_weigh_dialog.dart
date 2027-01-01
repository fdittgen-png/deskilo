// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- a weighed item asks its weight in its unit, from nothing: no weight is not a quantity. #4574 -- with the
// item's price, the cashier may sell it by price instead: the amount the customer asks for gives the exact weight
// (tillQuantityForAmount, the server's own computation), shown as it is typed, and the line's amount when the weight
// cannot come to it exactly.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/task_choice.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/till_line.dart';
import '../domain/till_quantity.dart';
import 'till_keypad_pad.dart';
import 'widgets/purchase_labels.dart';

/// What weighing answers: the weight typed (an exact quantity once read), or, sold by price, the weight the amount asked
/// gives and that amount (minor units).
typedef TillWeighed = ({String typed, int? askedMinor});

/// Asks the weight of [current]'s weighed item; with its [priceMinor] (minor units of one unit, above zero) the amount
/// asked may be typed instead. Null when cancelled.
Future<TillWeighed?> showTillWeighDialog(BuildContext context, {required TillLine current, int? priceMinor}) =>
    showTask<TillWeighed>(context, size: TaskSize.short, builder: (_) => _WeighDialog(current: current, priceMinor: priceMinor));

class _WeighDialog extends StatefulWidget {
  const _WeighDialog({required this.current, this.priceMinor});

  final TillLine current;
  final int? priceMinor;

  @override
  State<_WeighDialog> createState() => _WeighDialogState();
}

class _WeighDialogState extends State<_WeighDialog> {
  final _weight = TextEditingController();
  final _asked = TextEditingController();
  bool _byPrice = false;
  String? _error;

  int? get _price => (widget.priceMinor ?? 0) > 0 ? widget.priceMinor : null;

  @override
  void dispose() {
    _weight.dispose();
    _asked.dispose();
    super.dispose();
  }

  void _confirm() {
    if (!_byPrice) {
      // #4874 -- no weight, or a weight of 0, is said here, beside the field, and the dialog stays open
      if (tillQuantityOf(_weight.text) == null) {
        setState(() => _error = context.l10n.tillWeighFirst);
        return;
      }
      Navigator.of(context).pop((typed: _weight.text, askedMinor: null));
      return;
    }
    final asked = appFormatOf(context).parseMinor(_asked.text);
    final quantity = asked == null ? null : tillQuantityForAmount(_price!, asked);
    if (asked == null || quantity == null) {
      setState(() => _error = context.l10n.tillAskedInvalid);
      return;
    }
    Navigator.of(context).pop((typed: quantity, askedMinor: asked));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final unit = widget.current.unit;
    final price = _price;
    return TaskChoice(
      title: widget.current.name,
      help: HelpDot(l10n.tillWeightTitle(unit), anchor: MoneyHelpAnchor.moneyTillWeighed),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (price != null) ...[
            AppSegmentedChoice<bool>(
              key: const ValueKey('till-weigh-mode'),
              choices: [
                AppChoice(value: false, label: l10n.tillWeighByWeight, key: const ValueKey('till-weigh-by-weight')),
                AppChoice(value: true, label: l10n.tillWeighByPrice, key: const ValueKey('till-weigh-by-price')),
              ],
              selected: _byPrice,
              onSelected: (v) => setState(() {
                _byPrice = v;
                _error = null;
              }),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (_byPrice && price != null)
            _AskedField(key: const ValueKey('till-asked-field'), controller: _asked, priceMinor: price, unit: unit, error: _error, onSubmitted: _confirm)
          else
            AppTextField(
              key: const ValueKey('till-quantity'),
              controller: _weight,
              label: l10n.tillWeightTitle(unit),
              helper: l10n.tillWeightHint,
              error: _error, // #4874 -- a missing or zero weight is said here
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
              autofocus: true,
              onSubmitted: (_) => _confirm(),
            ),
          TillKeypadPad(key: ValueKey(_byPrice), target: TillKeypadTarget(_byPrice ? _asked : _weight)),
        ],
      ),
      actions: [
        TextButton(key: const ValueKey('till-quantity-cancel'), onPressed: () => Navigator.of(context).maybePop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(key: const ValueKey('till-quantity-confirm'), onPressed: _confirm, child: Text(MaterialLocalizations.of(context).okButtonLabel)),
      ],
    );
  }
}

/// The amount asked, and the weight it gives as it is typed; the line's own amount when that weight cannot come to it.
class _AskedField extends StatelessWidget {
  const _AskedField({super.key, required this.controller, required this.priceMinor, required this.unit, required this.error, required this.onSubmitted});

  final TextEditingController controller;
  final int priceMinor;
  final String unit;
  final String? error;
  final VoidCallback onSubmitted;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppTextField(
          key: const ValueKey('till-asked'),
          controller: controller,
          label: l10n.tillAskedTitle,
          helper: l10n.tillAskedHint,
          error: error,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
          autofocus: true,
          onSubmitted: (_) => onSubmitted(),
        ),
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            final asked = value.text.trim().isEmpty ? null : format.parseMinor(value.text);
            final quantity = asked == null ? null : tillQuantityForAmount(priceMinor, asked);
            if (asked == null || quantity == null) return const SizedBox.shrink();
            final sold = tillLineAmount(priceMinor, quantity);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.tillAskedGives(quantityTextInUnit(l10n, format, quantity, unit)), key: const ValueKey('till-asked-gives')),
                if (sold != null && sold != asked)
                  Text(l10n.tillAskedRounded(format.money(sold)), key: const ValueKey('till-asked-rounded')),
              ],
            );
          },
        ),
      ],
    );
  }
}
