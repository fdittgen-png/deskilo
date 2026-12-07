// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day packages of the pricing page (0042): the list, the switched-off ones behind a filter (#4650), the correction
// of one in its sheet and the row that adds one. A package is a record of its own: adding, correcting or switching it
// saves at once, apart from the page's one Save.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../domain/package.dart';
import '../../providers/money_providers.dart';
import 'billing_editor_sections.dart';
import 'billing_package_sheet.dart';
import 'vat_rate_field.dart';

class BillingPackagesSection extends ConsumerStatefulWidget {
  const BillingPackagesSection({
    super.key,
    required this.workspaceId,
    required this.packages,
    required this.currencyCode,
    required this.currencySymbol,
    required this.chargesVat,
    required this.rates,
  });

  /// The business the packages are added to; null while it is read.
  final String? workspaceId;
  final List<Package> packages;
  final String currencyCode;
  final String currencySymbol;
  final bool chargesVat;
  final List<VatRate> rates;

  @override
  ConsumerState<BillingPackagesSection> createState() => _BillingPackagesSectionState();
}

class _BillingPackagesSectionState extends ConsumerState<BillingPackagesSection> {
  final _name = TextEditingController();
  final _days = TextEditingController();
  final _price = TextEditingController();

  /// VAT rate of the package about to be added; '' = the workspace default. Like the price and the day count, it
  /// belongs to the package as created.
  String _vatRateId = '';

  /// #4650 -- what is wrong, by field, whether a package is being added, and whether the switched-off ones show.
  Map<String, String> _errors = const {};
  bool _busy = false;
  bool _showOff = false;

  @override
  void dispose() {
    _name.dispose();
    _days.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<bool> _run(String message, Future<void> Function() action) => runGuarded(
    context,
    domain: 'money',
    message: message,
    errorText: context.l10n.billingPackageNotSaved,
    action: action,
  );

  void _refresh() => ref
    ..invalidate(allPackagesProvider)
    ..invalidate(packagesProvider);

  Future<void> _add() async {
    final workspaceId = widget.workspaceId;
    if (workspaceId == null || _busy) return;
    final l10n = context.l10n;
    final name = _name.text.trim();
    final days = int.tryParse(_days.text.trim());
    final price = appFormatOf(context).parseMinor(_price.text);
    // #4650 -- each field that does not hold is said under it; one press adds one package
    final errors = {
      if (name.isEmpty) PackageField.name: l10n.sessionNameRequired,
      if (days == null || days < 1) PackageField.days: l10n.billingPackageDaysInvalid,
      if (price == null) PackageField.price: l10n.fieldProblemNotANumber,
    };
    setState(() {
      _errors = errors;
      _busy = errors.isEmpty;
    });
    if (errors.isNotEmpty || days == null || price == null) return;
    final added = await _run(
      'package create failed',
      () => ref
          .read(commercialTermsProvider)
          .createPackage(workspaceId, name: name, days: days, priceCents: price, vatRateId: _vatRateId),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (!added) return;
    _name.clear();
    _days.clear();
    _price.clear();
    setState(() => _vatRateId = '');
    _refresh();
    AppSnack.success(context, l10n.billingSaved);
  }

  /// #4650 -- corrects [package]: a purchase already made keeps its own name, days and amount.
  Future<void> _edit(Package package) async {
    final saved = await showPackageEditSheet(
      context,
      package: package,
      currencyCode: widget.currencyCode,
      save: ({required name, required days, required priceCents}) =>
          ref.read(commercialTermsProvider).updatePackage(package.id, name: name, days: days, priceCents: priceCents),
    );
    if (!saved || !mounted) return;
    _refresh();
    AppSnack.success(context, context.l10n.billingSaved);
  }

  Future<void> _toggle(Package package) async {
    if (!await _run(
      'package toggle failed',
      () => ref.read(commercialTermsProvider).updatePackage(package.id, active: !package.active),
    )) {
      return;
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #4644 -- the section's name and its hint stand beside this card (the billing page's sections)
        // #4646 -- a pack's switch writes at once: the page says so beside it
        Text(l10n.billingSwitchesApplyAtOnce, key: const ValueKey('billing-switches-at-once'), style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: AppSpacing.sm),
        // #4650 -- the switched-off packages only when asked for
        for (final package in widget.packages)
          if (package.active || _showOff)
            // #537 — currency + the pack's own VAT rate on the row.
            BillingPackageTile(
              package: package,
              currencyCode: widget.currencyCode,
              chargesVat: widget.chargesVat,
              rates: widget.rates,
              onToggle: () => _toggle(package),
              onEdit: () => _edit(package),
            ),
        if (widget.packages.any((p) => !p.active))
          SwitchListTile(
            key: const ValueKey('billing-packages-show-off'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.billingShowSwitchedOff),
            value: _showOff,
            onChanged: (v) => setState(() => _showOff = v),
          ),
        const SizedBox(height: AppSpacing.sm),
        BillingSectionHeader(title: l10n.billingNewPackage, anchor: HelpAnchor.billingPackageNew, small: true),
        // #4644 -- the new package's VAT rate with its other fields, before its Add: it is the package's, not a setting
        VatRateField(
          key: const ValueKey('billing-vat-rate-field'),
          rates: widget.rates,
          value: _vatRateId,
          onChanged: (id) => setState(() => _vatRateId = id),
        ),
        BillingNewPackageRow(
          currencySymbol: widget.currencySymbol,
          name: _name,
          days: _days,
          price: _price,
          onAdd: _add,
          errors: _errors,
          busy: _busy,
        ),
      ],
    );
  }
}
