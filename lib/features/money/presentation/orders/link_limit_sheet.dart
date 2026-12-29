// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../../core/format/amount_input.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/link_auto_limit.dart';

const _percent = 'percent', _amount = 'amount';

/// Asks up to where changes are taken over by themselves, starting with [limit]. [save] gives what was refused, in words,
/// or null when it is saved.
Future<void> askLinkLimit(
  BuildContext context, {
  required LinkAutoLimit limit,
  required Future<String?> Function(LinkAutoLimit limit) save,
}) async {
  final (l10n, fmt) = (context.l10n, appFormatOf(context));
  final (locale, currency) = (Localizations.localeOf(context).toString(), fmt.currencyCode);
  final fields = FormControllers({
    if (limit.percent case final percent?) _percent: fmt.number(percent, decimals: limit.percentTenths! % 10 == 0 ? 0 : 1),
    if (limit.cents case final cents?) _amount: amountInputText(cents, currency: currency, locale: locale),
  });
  AmountRead amount() => readAmountInput(fields.text(_amount), locale: locale, currency: currency, allowNegative: false);
  int? tenths() => LinkAutoLimit.tenthsOf(parseDecimalInput(fields.text(_percent), locale: locale));
  await showScopedFormSheet(
    context,
    (ref) => AppFormSheet(
      title: l10n.linkAutoLimitSet,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('link-limit-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text(_percent).isNotEmpty && tenths() == null) _percent: l10n.linkAutoLimitPercentWrong,
        if (amount().problem case final problem?) _amount: amountInputProblemText(l10n, problem, currency: currency),
      },
      onSubmit: () => save(LinkAutoLimit(percentTenths: tenths(), cents: amount().minor)),
      builder: (context, refresh) => [
        Text(l10n.linkAutoLimitMeasure),
        const FormGap(),
        AppTextField(
          key: const ValueKey('link-limit-percent'),
          controller: fields[_percent],
          fieldKey: _percent,
          label: l10n.linkAutoLimitPercentField,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('link-limit-amount'),
          controller: fields[_amount],
          fieldKey: _amount,
          label: l10n.linkAutoLimitAmountField,
          currency: currency,
          allowNegative: false,
        ),
      ],
    ),
  );
}
