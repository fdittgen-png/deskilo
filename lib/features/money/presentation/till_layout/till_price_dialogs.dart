// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4476 -- the till's two price keys: Price override asks a price and its reason, kept on the receipt (#4537: a reason of
// the business's list may be picked, its name the words unless others are typed); Discount asks a
// percentage off the item's price. Both read the number in the reader's own decimal mark and hand it on as an exact
// decimal with a point; whether this cashier may, and within which limit, is the server's to say.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/cash_reason.dart';
import '../../domain/counter_till.dart';
import '../../providers/till_drawer_providers.dart';
import '../till_drawer/cash_reason_text.dart';
import '../till_keypad_pad.dart';

/// What a changed price is set to: the price, its words and the business's coded reason picked, if any.
typedef TillPriceSet = ({String price, String reason, String? code});

/// The price and reason for [line] in [workspaceId], or null when the cashier went back; [typed] is what the keypad held.
Future<TillPriceSet?> showTillPriceDialog(BuildContext context, TillLine line, {String? typed, required String workspaceId}) =>
    showTask<TillPriceSet>(context, size: TaskSize.short, builder: (_) => _PriceDialog(line: line, typed: typed, discount: false, workspaceId: workspaceId));

/// The discount in percent for [line], or null when the cashier went back; [typed] is what the keypad held.
Future<String?> showTillDiscountDialog(BuildContext context, TillLine line, {String? typed}) async =>
    (await showTask<TillPriceSet>(context, size: TaskSize.short, builder: (_) => _PriceDialog(line: line, typed: typed, discount: true)))?.price;

class _PriceDialog extends ConsumerStatefulWidget {
  const _PriceDialog({required this.line, required this.typed, required this.discount, this.workspaceId});

  final TillLine line;
  final String? typed;
  final bool discount;

  /// The business whose reasons a changed price offers; null for a discount.
  final String? workspaceId;

  @override
  ConsumerState<_PriceDialog> createState() => _PriceDialogState();
}

class _PriceDialogState extends ConsumerState<_PriceDialog> {
  late final TextEditingController _amount = TextEditingController(text: widget.typed ?? '');
  late final TextEditingController _reason = TextEditingController(text: widget.line.priceReason ?? '');
  late String? _code = widget.line.priceReasonCode;
  bool _unreadable = false;

  /// [r] picked (or, picked again, put down): its name fills the words while they are empty or another reason's name.
  void _pick(CashReason r, List<CashReason> offered) {
    final l10n = context.l10n;
    final names = {for (final o in offered) cashReasonLabel(l10n, o)};
    final words = _reason.text.trim();
    setState(() {
      _code = _code == r.code ? null : r.code;
      if (words.isEmpty || names.contains(words)) _reason.text = _code == null ? '' : cashReasonLabel(l10n, r);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _reason.dispose();
    super.dispose();
  }

  void _done() {
    final exact = decimalTextFromInput(_amount.text, locale: appFormatOf(context).locale, grouping: false);
    if (exact == null || exact.isEmpty) {
      setState(() => _unreadable = true);
      return;
    }
    Navigator.of(context).pop((price: exact, reason: _reason.text.trim(), code: _code));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final d = widget.discount;
    final ws = widget.workspaceId;
    // #4537 -- the business's reasons of a changed price; none while they are read or where it has none
    final offered = d || ws == null ? const <CashReason>[] : cashReasonsFor(ref.watch(cashReasonsProvider(ws)).value ?? const [], CashReasonProcess.priceOverride); // empty-ok: the words alone are a reason
    return TaskChoice(
      title: widget.line.name,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            key: ValueKey(d ? 'till-discount-percent' : 'till-price-amount'),
            controller: _amount,
            label: d ? l10n.tillDiscountField : l10n.tillPriceField,
            error: _unreadable ? l10n.tillPriceUnreadable : null,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
            autofocus: true,
          ),
          TillKeypadPad(target: TillKeypadTarget(_amount)),
          if (!d && offered.isNotEmpty) ...[
            const FormGap(),
            AppChoiceChips<CashReason>(
              key: const ValueKey('till-price-reasons'),
              choices: [
                for (final r in offered)
                  AppChoice(value: r, label: cashReasonLabel(l10n, r), key: ValueKey('till-price-reason-${r.code}')),
              ],
              selected: offered.where((r) => r.code == _code).firstOrNull,
              onSelected: (r) => _pick(r, offered),
            ),
          ],
          if (!d) ...[
            const FormGap(),
            AppTextField(
              key: const ValueKey('till-price-reason'),
              controller: _reason,
              label: l10n.tillPriceReason,
              helper: l10n.tillPriceReasonHint,
              maxLength: TillLine.priceReasonMaxLength,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(key: const ValueKey('till-price-cancel'), onPressed: () => Navigator.of(context).maybePop(), child: Text(MaterialLocalizations.of(context).cancelButtonLabel)),
        FilledButton(key: const ValueKey('till-price-confirm'), onPressed: _done, child: Text(MaterialLocalizations.of(context).okButtonLabel)),
      ],
    );
  }
}
