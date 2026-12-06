// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4650 -- a package corrected: its name, its days and its price. A purchase keeps the name, the days and the amount it
// was bought at (they are written on the member's account line when it is bought), so correcting a package changes no
// purchase already made; one made by mistake is switched off and kept out of the list.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/package.dart';
import 'billing_editor_sections.dart' show PackageField;

/// Opens the correction of [package]; [save] sends the name, the days and the price, and throws a refusal. True once
/// saved.
Future<bool> showPackageEditSheet(
  BuildContext context, {
  required Package package,
  required String currencyCode,
  required Future<void> Function({required String name, required int days, required int priceCents}) save,
}) {
  final l10n = context.l10n;
  final fields = FormControllers({
    PackageField.name: package.name,
    PackageField.days: '${package.days}',
    // #4652 -- written as the reader writes an amount
    PackageField.price: amountInputText(package.priceCents, currency: currencyCode, locale: appFormatOf(context).locale),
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
        if (fields.text(PackageField.name).trim().isEmpty) PackageField.name: l10n.sessionNameRequired,
        if ((int.tryParse(fields.text(PackageField.days).trim()) ?? 0) < 1) PackageField.days: l10n.billingPackageDaysInvalid,
        if (format.parseMinor(fields.text(PackageField.price)) == null) PackageField.price: l10n.fieldProblemNotANumber,
      },
      onSubmit: () async {
        try {
          await save(
            name: fields.text(PackageField.name).trim(),
            days: int.parse(fields.text(PackageField.days).trim()),
            priceCents: format.parseMinor(fields.text(PackageField.price))!,
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'a package was not corrected', error: e, stackTrace: st);
          return l10n.billingPackageNotSaved;
        }
      },
      builder: (context, refresh) => [
        Text(l10n.billingPackageEditNote, style: Theme.of(context).textTheme.bodySmall),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-package-edit-name'),
          controller: fields[PackageField.name],
          fieldKey: PackageField.name,
          label: l10n.billingPackageName,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-package-edit-days'),
          controller: fields[PackageField.days],
          fieldKey: PackageField.days,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: l10n.billingPackageDays,
        ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('billing-package-edit-price'),
          controller: fields[PackageField.price],
          fieldKey: PackageField.price,
          label: l10n.servicesPrice,
          currency: currencyCode,
          allowNegative: false,
        ),
      ],
    ),
  );
}
