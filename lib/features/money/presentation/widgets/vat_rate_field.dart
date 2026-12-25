// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart' show FormGap;
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/new_service_supply.dart';

/// Which VAT rate a catalogue entry is taxed at (0072).
///
/// Renders NOTHING when the workspace has no rates OR its declared
/// regime charges no VAT (#484 — an exempt association must not be asked
/// to tax a service): a workspace that charges no VAT should not have to
/// look at a field that can only say "none". '' is the value meaning
/// "the workspace default", so an owner who later changes that default
/// does not have to revisit every service. The 0095 server gate is the
/// enforcement; this is the honest UI for it.
class VatRateField extends ConsumerWidget {
  const VatRateField({
    super.key,
    required this.rates,
    required this.value,
    required this.onChanged,
    this.dropdownKey = const ValueKey('vat-rate-field'),
  });

  final List<VatRate> rates;

  /// Key of the inner dropdown — override when two pickers share a
  /// screen (#542: the billing page has the pack AND the tariff one).
  final Key dropdownKey;

  /// A rate id, or '' for the workspace default.
  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final regime = vatRegimeFromWire(
        ref.watch(currentWorkspaceProvider).value?.vatRegime);
    // #544 — rate pickers are VAT MANAGEMENT: with the feature off the
    // picker disappears everywhere at once and stored rates keep
    // applying (the flag hides configuration, never the tax math).
    if (rates.isEmpty ||
        regime != VatRegime.vatRegistered ||
        !ref
            .watch(enabledFeaturesSyncProvider)
            .contains(WorkspaceFeature.vatManagement)) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    // A rate that was deactivated after this item pointed at it is still
    // its rate: keep showing the default entry rather than silently
    // re-taxing it here.
    final known = rates.any((rate) => rate.id == value);
    // #4704 -- the kit's dropdown
    return AppDropdownField<String>(
      key: dropdownKey,
      label: l10n.vatServiceRate,
      value: known ? value : '',
      items: [
        ('', l10n.vatServiceRateDefault),
        for (final rate in rates) (rate.id, _vatRateOption(appFormatOf(context), rate)),
      ],
      onChanged: (picked) => onChanged(picked ?? ''),
    );
  }
}

/// How a rate reads in a picker: 'Standard (20 %)'.
String _vatRateOption(AppFormat format, VatRate rate) =>
    '${rate.label} (${format.ratePercent(rate.percent)})';

/// #3864 — the class a new service starts from in this workspace
/// ([newServiceSupplyClass]): read once, when the form opens.
SupplyClass newServiceSupplyClassIn(WidgetRef ref) => newServiceSupplyClass(
  booksPlaces: ref
      .read(enabledFeaturesSyncProvider)
      .contains(WorkspaceFeature.placeBooking),
);

/// #2354 — where a catalogue service is supplied for VAT.
///
/// Renders NOTHING unless the workspace charges VAT and either
/// `supplyClassification` is on or the business books no places
/// ([asksSupplyClass], #3864): a seller that charges no VAT has no place of
/// supply to choose. Each choice says how it is taxed. The server freezes
/// the choice on each charge; this field only edits the service.
class SupplyClassField extends ConsumerWidget {
  const SupplyClassField({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final SupplyClass value;
  final ValueChanged<SupplyClass> onChanged;

  /// Whether the business of [ref] chooses a place of supply at all.
  static bool _asked(WidgetRef ref) {
    final enabled = ref.watch(enabledFeaturesSyncProvider);
    return asksSupplyClass(
      vatRegistered: vatRegimeFromWire(ref.watch(currentWorkspaceProvider).value?.vatRegime) == VatRegime.vatRegistered,
      classifies: enabled.contains(WorkspaceFeature.supplyClassification),
      booksPlaces: enabled.contains(WorkspaceFeature.placeBooking),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!_asked(ref)) return const SizedBox.shrink();
    final l10n =
        context.l10n;
    // #4441 — a class this app does not know is shown as such and kept: it
    // is not offered, and no other class stands in for it.
    if (value == SupplyClass.unknown) {
      return AppDropdownField<SupplyClass>(
        key: const ValueKey('supply-class-unknown'),
        label: l10n.supplyClassLabel,
        value: SupplyClass.unknown,
        items: [(SupplyClass.unknown, l10n.supplyClassUnknown)],
        // shown and kept, never chosen
        onChanged: null,
      );
    }
    // #4704 -- the kit's dropdown: each class says how it is taxed under its name
    return AppDropdownField<SupplyClass>(
      key: const ValueKey('supply-class-field'),
      label: l10n.supplyClassLabel,
      helper: l10n.supplyClassHelper,
      value: value,
      items: [for (final supply in _offered) (supply, _label(l10n, supply))],
      itemKey: (supply) => ValueKey('supply-class-${supply.wire}'),
      details: (supply) => switch (supply) {
        SupplyClass.property => l10n.supplyClassPropertyMeaning,
        SupplyClass.general => l10n.supplyClassGeneralMeaning,
        SupplyClass.unknown => l10n.supplyClassUnknown,
      },
      onChanged: (picked) => onChanged(picked ?? value),
    );
  }

  /// The classes a person may choose: never one this app does not know.
  static const _offered = [SupplyClass.property, SupplyClass.general];

  /// The name of [supply] as the choice shows it.
  static String _label(AppLocalizations l10n, SupplyClass supply) =>
      switch (supply) {
        SupplyClass.property => l10n.supplyClassProperty,
        SupplyClass.general => l10n.supplyClassGeneral,
        SupplyClass.unknown => l10n.supplyClassUnknown,
      };
}

/// The place of supply behind "More": closed, with one line that says its value, since it is derived and seldom changed.
/// Nothing where [SupplyClassField] asks nothing.
class SupplyClassMore extends ConsumerWidget {
  const SupplyClassMore({super.key, required this.value, required this.onChanged});

  final SupplyClass value;
  final ValueChanged<SupplyClass> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!SupplyClassField._asked(ref)) return const SizedBox.shrink();
    final l10n = context.l10n;
    return ExpansionTile(
      key: const ValueKey('services-more'),
      title: Text(l10n.featureMore),
      subtitle: Text(l10n.serviceSupplyLine(SupplyClassField._label(l10n, value))),
      tilePadding: EdgeInsets.zero,
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // room for the label, which stands above the field's line
        const FormGap.small(),
        SupplyClassField(key: const ValueKey('services-supply-class-field'), value: value, onChanged: onChanged),
      ],
    );
  }
}
