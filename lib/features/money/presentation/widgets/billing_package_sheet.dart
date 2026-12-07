// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4650 -- a package corrected: its name, its days and its price. A purchase keeps the name, the days and the amount it
// was bought at (they are written on the member's account line when it is bought), so correcting a package changes no
// purchase already made; one made by mistake is switched off and kept out of the list.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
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
  // #4689 -- a task beside the packages' table at the desk, a sheet on a phone
  return showTask<bool>(
    context,
    size: TaskSize.standard,
    builder: (_) => AppFormSheet(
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
  ).then((saved) => saved ?? false);
}

/// #4689 -- a new package, added in a task beside the packages' table: its name, its days, its price and the VAT rate
/// it is sold at ('' = the business's default). [add] sends it and throws a refusal.
class BillingNewPackageTask extends StatefulWidget {
  const BillingNewPackageTask({super.key, required this.currencyCode, required this.vatField, required this.add});

  final String currencyCode;

  /// The VAT rate field, given the rate picked and told the one picked; nothing where no VAT is charged.
  final Widget Function(String vatRateId, ValueChanged<String> onChanged) vatField;
  final Future<void> Function({required String name, required int days, required int priceCents, required String vatRateId})
  add;

  /// True once the package is added.
  Future<bool> open(BuildContext context) async =>
      await showTask<bool>(context, size: TaskSize.standard, builder: (_) => this) ?? false;

  @override
  State<BillingNewPackageTask> createState() => _BillingNewPackageTaskState();
}

class _BillingNewPackageTaskState extends State<BillingNewPackageTask> {
  final _fields = FormControllers({PackageField.name: '', PackageField.days: '', PackageField.price: ''});
  String _vatRateId = '';

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    return AppFormSheet(
      title: l10n.billingNewPackage,
      submitLabel: l10n.billingAddPackage,
      submitKey: const ValueKey('billing-add-package'),
      // #4650 -- each field that does not hold is said under it; one press adds one package
      validate: () => {
        if (_fields.text(PackageField.name).trim().isEmpty) PackageField.name: l10n.sessionNameRequired,
        if ((int.tryParse(_fields.text(PackageField.days).trim()) ?? 0) < 1) PackageField.days: l10n.billingPackageDaysInvalid,
        if (format.parseMinor(_fields.text(PackageField.price)) == null) PackageField.price: l10n.fieldProblemNotANumber,
      },
      onSubmit: () async {
        try {
          await widget.add(
            name: _fields.text(PackageField.name).trim(),
            days: int.parse(_fields.text(PackageField.days).trim()),
            priceCents: format.parseMinor(_fields.text(PackageField.price))!,
            vatRateId: _vatRateId,
          );
          return null;
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'a package was not added', error: e, stackTrace: st);
          return l10n.billingPackageNotSaved;
        }
      },
      builder: (context, refresh) => [
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: HelpDot(l10n.helpTopicBilling, anchor: HelpAnchor.billingPackageNew),
        ),
        AppTextField(
          key: const ValueKey('billing-package-name'),
          controller: _fields[PackageField.name],
          fieldKey: PackageField.name,
          label: l10n.billingPackageName,
        ),
        const FormGap(),
        AppTextField(
          key: const ValueKey('billing-package-days'),
          controller: _fields[PackageField.days],
          fieldKey: PackageField.days,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          label: l10n.billingPackageDays,
        ),
        const FormGap(),
        AppAmountField(
          key: const ValueKey('billing-package-price'),
          controller: _fields[PackageField.price],
          fieldKey: PackageField.price,
          label: l10n.servicesPrice,
          currency: widget.currencyCode,
          allowNegative: false,
        ),
        const FormGap(),
        // #4644 -- the package's VAT rate with its other fields: it is the package's, not a setting
        widget.vatField(_vatRateId, (id) {
          _vatRateId = id;
          refresh();
        }),
      ],
    );
  }
}
