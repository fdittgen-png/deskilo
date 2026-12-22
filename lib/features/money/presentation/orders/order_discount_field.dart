// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The discount on the whole order, in percent, as the order editor asks for it. It stands in place of what was agreed
// with the customer; the server takes it off each line's list price and the lines above show the answer. What is typed
// goes into the header as it is, so a mistake is said here and refused by the server, and never lost.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/customer_order_header.dart';
import '../../domain/order_discount.dart';

/// The discount field of the order being edited.
class OrderDiscountInput extends ConsumerStatefulWidget {
  const OrderDiscountInput({
    required this.header,
    required this.onChanged,
    required this.locked,
    required this.confirmedBefore,
    super.key,
  });

  final CustomerOrderHeader header;
  final ValueChanged<CustomerOrderHeader> onChanged;

  /// While a save runs nothing changes.
  final bool locked;

  /// Whether the order was confirmed before: the discount its amendment opened with stays allowed, whatever the
  /// business allows now.
  final bool confirmedBefore;

  @override
  ConsumerState<OrderDiscountInput> createState() => _OrderDiscountInputState();
}

class _OrderDiscountInputState extends ConsumerState<OrderDiscountInput> {
  late final String? _confirmed = widget.confirmedBefore ? widget.header.discountPercent : null;
  TextEditingController? _text;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // the stored text has a point; the person reads and writes numbers their own way
    _text ??= TextEditingController(
      text: widget.header.discountText.replaceFirst('.', decimalSeparatorOf(appFormatOf(context).locale)),
    );
  }

  @override
  void dispose() {
    _text?.dispose();
    super.dispose();
  }

  /// Hands the header on with what is typed: decimal text when it is a number, else the words themselves.
  void _typed(String text) => widget.onChanged(
    widget.header.withDiscount(decimalTextFromInput(text, grouping: false) ?? text.trim()),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final most = orderDiscountMost(ref.watch(activeSettingsProvider));
    final problem = orderDiscountProblem(widget.header.discountText, most: most, confirmed: _confirmed);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AppTextField(
        key: const ValueKey('order-discount'),
        controller: _text!,
        label: l10n.orderDiscountField,
        helper: l10n.orderDiscountHelper,
        error: switch (problem) {
          OrderDiscountProblem.shape => l10n.orderDiscountShape,
          OrderDiscountProblem.aboveMost => l10n.orderDiscountAboveMost(format.ratePercent(most)),
          null => null,
        },
        readOnly: widget.locked,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        // either separator is a decimal point to somebody; what the number means is judged above
        inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
        suffixText: '%',
        onChanged: _typed,
      ),
    );
  }
}
