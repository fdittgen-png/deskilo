// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The day packages of the pricing page (0042): #4689 a table (each package's switch in its row), the switched-off ones
// behind a filter (#4650), the correction of one and the adding of one in a task beside the table. A package is a record of its own: adding, correcting or switching it
// saves at once, apart from the page's one Save.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/records_in_section.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/package.dart';
import '../../providers/money_providers.dart';
import '../vat_price_label.dart';
import 'billing_package_sheet.dart';
import 'vat_rate_field.dart';

class BillingPackagesSection extends ConsumerStatefulWidget {
  const BillingPackagesSection({
    super.key,
    required this.workspaceId,
    required this.packages,
    required this.currencyCode,
    required this.chargesVat,
    required this.rates,
  });

  /// The business the packages are added to; null while it is read.
  final String? workspaceId;
  final List<Package> packages;
  final String currencyCode;
  final bool chargesVat;
  final List<VatRate> rates;

  @override
  ConsumerState<BillingPackagesSection> createState() => _BillingPackagesSectionState();
}

class _BillingPackagesSectionState extends ConsumerState<BillingPackagesSection> {
  /// #4650 -- whether the switched-off packages show.
  bool _showOff = false;

  void _refresh() => ref
    ..invalidate(allPackagesProvider)
    ..invalidate(packagesProvider);

  Future<void> _add() async {
    final workspaceId = widget.workspaceId;
    if (workspaceId == null) return;
    final added = await BillingNewPackageTask(
      currencyCode: widget.currencyCode,
      vatField: (id, onChanged) => VatRateField(
        key: const ValueKey('billing-vat-rate-field'),
        rates: widget.rates,
        value: id,
        onChanged: onChanged,
      ),
      add: ({required name, required days, required priceCents, required vatRateId}) => ref
          .read(commercialTermsProvider)
          .createPackage(workspaceId, name: name, days: days, priceCents: priceCents, vatRateId: vatRateId),
    ).open(context);
    if (!added || !mounted) return;
    _refresh();
    AppSnack.success(context, context.l10n.billingSaved);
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
    if (!await runGuarded(
      context,
      domain: 'money',
      message: 'package toggle failed',
      errorText: context.l10n.billingPackageNotSaved,
      action: () => ref.read(commercialTermsProvider).updatePackage(package.id, active: !package.active),
    )) {
      return;
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(widget.currencyCode);
    final shown = [
      for (final p in widget.packages)
        if (p.active || _showOff) p,
    ];
    String? vat(Package p) {
      final rate = vatRateSuffix(chargesVat: widget.chargesVat, rates: widget.rates, vatRateId: p.vatRateId, format: format);
      return rate == null ? null : l10n.priceVatIncluded(rate);
    }

    // #3947 -- the switch is announced with the package it turns on
    Widget onOff(Package p) => Semantics(
      label: p.name,
      child: Switch(key: ValueKey('billing-switch-${p.id}'), value: p.active, onChanged: (_) => _toggle(p)),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // #4646 -- a pack's switch writes at once: the page says so beside it
        Text(
          l10n.billingSwitchesApplyAtOnce,
          key: const ValueKey('billing-switches-at-once'),
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        RecordsInSection(
          rows: shown.length,
          table: RecordsTable<Package>(
            tableId: 'billing-packages',
            rows: shown,
            keyOf: (p) => p.id,
            searchText: (p) => p.name,
            onOpen: _edit,
            empty: Text(l10n.billingPackagesNone),
            cardBuilder: (context, p) => ListTile(
              key: ValueKey('package-${p.id}'),
              contentPadding: EdgeInsets.zero,
              onTap: () => _edit(p),
              title: Text(p.name),
              subtitle: Text(
                [l10n.billingPackageSummary(p.days, money.formatMinor(p.priceCents)), ?vat(p)].join(' · '),
              ),
              trailing: onOff(p),
            ),
            columns: [
              RecordColumn(
                id: 'name',
                label: l10n.billingPackageName,
                flex: 4,
                hideable: false,
                sortKey: (p) => p.name.toLowerCase(),
                cell: (_, p) => Text(p.name, key: ValueKey('package-${p.id}'), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'days',
                label: l10n.billingPackageDays,
                flex: 2,
                numeric: true,
                sortKey: (p) => p.days,
                cell: (_, p) => Text('${p.days}'),
              ),
              RecordColumn(
                id: 'price',
                label: l10n.servicesPrice,
                flex: 3,
                numeric: true,
                sortKey: (p) => p.priceCents,
                cell: (_, p) => Text(money.formatMinor(p.priceCents)),
              ),
              RecordColumn(
                id: 'vat',
                label: l10n.billingVatColumn,
                flex: 3,
                cell: (_, p) => Text(vat(p) ?? '', overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(id: 'on', label: l10n.billingOnColumn, flex: 2, hideable: false, cell: (_, p) => onOff(p)),
            ],
          ),
        ),
        // #4650 -- the switched-off packages only when asked for
        if (widget.packages.any((p) => !p.active))
          SwitchListTile(
            key: const ValueKey('billing-packages-show-off'),
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.billingShowSwitchedOff),
            value: _showOff,
            onChanged: (v) => setState(() => _showOff = v),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: FilledButton.tonalIcon(
            key: const ValueKey('billing-new-package'),
            onPressed: widget.workspaceId == null ? null : _add,
            icon: const Icon(Icons.add),
            label: Text(l10n.billingAddPackage),
          ),
        ),
      ],
    );
  }
}
