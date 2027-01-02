// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two forms of a paid sale without a receipt: the rest the card did not pay, taken before the sale is finished, and
// the card payment given back at the terminal, recorded with the reference on its slip.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/counter_book.dart' show TenderKind;
import '../domain/counter_hanging.dart';
import '../domain/counter_till.dart' show TillTender;

const _referenceField = 'reference';

/// Asks how the rest of [sale] is paid, cash, by meal voucher where the business takes them ([vouchers]) or another way, and finishes it with [finish], which answers null or the
/// refusal in words. True once the sale has its receipt.
Future<bool> showCounterHangingRestSheet(BuildContext context, {required HangingSale sale, required int leftMinor, bool vouchers = false, required Future<String?> Function(TillTender rest) finish}) {
  final l10n = context.l10n;
  final money = appFormatOf(context).moneyIn(sale.receipt.currency);
  var kind = TenderKind.cash;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.counterHangingLeft(money.formatMinor(leftMinor)),
      submitLabel: l10n.counterHangingFinish,
      submitKey: const ValueKey('counter-hanging-rest-submit'),
      onSubmit: () => finish(TillTender(kind: kind.wire, amountMinor: leftMinor)),
      builder: (context, refresh) => [
        Text(l10n.counterHangingRestHint),
        const FormGap(),
        AppChoiceChips<TenderKind>(
          key: const ValueKey('counter-hanging-rest-kind'),
          choices: [
            AppChoice(value: TenderKind.cash, label: l10n.counterSaleTenderCash, key: const ValueKey('counter-hanging-rest-cash')),
            if (vouchers)
              AppChoice(value: TenderKind.mealVoucher, label: l10n.counterSaleTenderMealVoucher, key: const ValueKey('counter-hanging-rest-voucher')),
            AppChoice(value: TenderKind.other, label: l10n.counterSaleTenderOther, key: const ValueKey('counter-hanging-rest-other')),
          ],
          selected: kind,
          onSelected: (v) {
            kind = v;
            refresh();
          },
        ),
      ],
    ),
  );
}

/// Records that the card payment of [sale] was given back at the terminal: says that no money moves here, and asks for
/// the reference on the slip. [giveBack] answers null or the refusal in words. True once it is recorded.
Future<bool> showCounterHangingGiveBackSheet(BuildContext context, {required HangingSale sale, required Future<String?> Function(String reference) giveBack}) {
  final l10n = context.l10n;
  final money = appFormatOf(context).moneyIn(sale.receipt.currency);
  final fields = FormControllers({_referenceField: ''});
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.counterHangingGiveBack,
      submitLabel: l10n.counterHangingGiveBack,
      submitKey: const ValueKey('counter-hanging-back-submit'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields[_referenceField].text.trim().isEmpty) _referenceField: l10n.refusalSaleReference,
      },
      onSubmit: () => giveBack(fields[_referenceField].text.trim()),
      builder: (context, refresh) => [
        Text(l10n.counterHangingGiveBackHint(money.formatMinor(sale.paidMinor)), key: const ValueKey('counter-hanging-back-hint')),
        const FormGap(),
        AppTextField(
          key: const ValueKey('counter-hanging-back-reference'),
          controller: fields[_referenceField],
          fieldKey: _referenceField,
          label: l10n.counterHangingReference,
          maxLength: counterSlipReferenceMaxLength,
        ),
      ],
    ),
  );
}
