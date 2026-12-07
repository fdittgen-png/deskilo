// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #985 / #4659 -- a change by law: the new value of a rate and the day it takes effect, asked as a task (a side panel at
// the desk, a sheet on a phone). The day is the kit's date field, typed in the reader's format or picked; a wrong rate
// or day is said under its field and the task stays open with both values.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/app_format.dart' show DateShape;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_kit.dart';

/// The new value of a rate and the day it applies from.
typedef VatLawChange = ({double percent, DateTime day});

abstract final class _F {
  static const percent = 'percent';
  static const day = 'day';
}

/// Asks the new value of a rate whose current version started on [since]; [percent] and [day] come prefilled (a
/// change the law has already decided). Null when the person cancels.
Future<VatLawChange?> showVatChangeByLawTask(
  BuildContext context, {
  required DateTime since,
  required String percent,
  required DateTime day,
}) async {
  final l10n = context.l10n;
  final fields = FormControllers({_F.percent: percent});
  DateRead read = (date: day, problem: null);
  final sinceText = appFormatOf(context).dates(DateShape.date).format(since);
  final after = DateTime(since.year, since.month, since.day + 1);
  VatLawChange? change;
  double? percentOf() {
    final value = parseDecimalInput(fields.text(_F.percent), grouping: false)?.toDouble();
    return value == null || value < 0 || value > 99.99 ? null : value;
  }

  await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.vatChangeByLaw,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('vat-law-confirm'),
      onDispose: fields.dispose,
      validate: () {
        final date = read.date;
        return {
          if (percentOf() == null) _F.percent: l10n.vatNewPercentInvalid,
          // a day before the rate's start is the field's range: said as what the change needs
          if (read.problem == DateInputProblem.outOfRange)
            _F.day: l10n.vatEffectiveDateAfter(sinceText)
          else if (read.problem case final p?)
            _F.day: dateInputProblemText(l10n, p)
          else if (date == null)
            _F.day: l10n.dateFieldMalformed
          else if (date.isBefore(after))
            _F.day: l10n.vatEffectiveDateAfter(sinceText),
        };
      },
      onSubmit: () async {
        change = (percent: percentOf()!, day: read.date!);
        return null;
      },
      builder: (context, refresh) => [
        Text(l10n.vatChangeByLawExplainer, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        AppTextField(
          key: const ValueKey('vat-law-percent'),
          controller: fields[_F.percent],
          fieldKey: _F.percent,
          label: l10n.vatNewPercent,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[0-9.,]'))],
        ),
        const FormGap(),
        AppDateField(
          key: const ValueKey('vat-law-date'),
          fieldKey: _F.day,
          label: l10n.vatEffectiveDate,
          value: day,
          first: after,
          isRequired: true,
          onChanged: (r) => read = r,
        ),
      ],
    ),
  );
  return change;
}
