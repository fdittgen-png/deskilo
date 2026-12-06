// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4650 -- a package corrected: its name, its days and its price. A purchase keeps the name, the days and the amount it
// was bought at (they are written on the member's account line when it is bought), so correcting a package changes no
// purchase already made; one made by mistake is switched off and kept out of the list.
import 'package:flutter/material.dart';

import '../../../../core/format/cents.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/package.dart';

/// Opens the correction of [package]; [save] sends the name, the days and the price, and throws a refusal. True once
/// saved.
Future<bool> showPackageEditSheet(
  BuildContext context, {
  required Package package,
  required String currencySymbol,
  required Future<void> Function({required String name, required int days, required int priceCents}) save,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({
    'name': package.name,
    'days': '${package.days}',
    'price': centsToMajor(package.priceCents),
  });
  final format = appFormatOf(context);
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.billingPackageEdit,
      submitLabel: MaterialLocalizations.of(context).saveButtonLabel,
      submitKey: const ValueKey('billing-package-edit-save'),
      onDispose: fields.dispose,
      validate: () => {
        if (fields.text('name').trim().isEmpty) 'name': l10n.sessionNameRequired,
        if ((int.tryParse(fields.text('days').trim()) ?? 0) < 1) 'days': l10n.billingPackageDaysInvalid,
        if (format.parseMinor(fields.text('price')) == null) 'price': l10n.fieldProblemNotANumber,
      },
      onSubmit: () async {
        try {
          await save(
            name: fields.text('name').trim(),
            days: int.parse(fields.text('days').trim()),
            priceCents: format.parseMinor(fields.text('price'))!,
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'a package was not corrected', error: e, stackTrace: st);
          return l10n.workspaceGenericError;
        }
      },
      builder: (context, refresh) => [
        Text(l10n.billingPackageEditNote, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-package-edit-name'),
          controller: fields['name'],
          fieldKey: 'name',
          label: l10n.billingPackageName,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-package-edit-days'),
          controller: fields['days'],
          fieldKey: 'days',
          keyboardType: TextInputType.number,
          label: l10n.billingPackageDays,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-package-edit-price'),
          controller: fields['price'],
          fieldKey: 'price',
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          label: l10n.servicesPrice,
          suffixText: currencySymbol,
        ),
      ],
    ),
  );
}
