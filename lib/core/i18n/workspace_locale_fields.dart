// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/context_l10n.dart';
import '../time/clock.dart';
import '../ui/dropdown_field.dart';
import '../ui/form_kit.dart';
import '../ui/kit/field_pair.dart';
import 'money_format.dart';
import 'time_zone_picker.dart';
import 'time_zones.dart';

/// The workspace's currency and time zone, as PICKERS (#711).
///
/// Both were free-text fields: `EURO` reached invoices and
/// `Europe/Pairs` silently fell every booking window back to the device
/// clock. The currency list is what the app can format (each code with
/// its symbol and its own number of decimals); the zone search is over
/// the IANA database the clock installs from. The row refuses anything
/// else (0132), so these are the only way a valid value gets in.
///
/// Controllers stay with the caller, which owns the form and its save.
class WorkspaceLocaleFields extends ConsumerWidget {
  const WorkspaceLocaleFields({
    super.key,
    required this.currency,
    required this.timezone,
    required this.enabled,
    required this.onTimezonePicked,
    this.currencyLocked = false,
    this.beside = false,
  });

  final TextEditingController currency;
  final TextEditingController timezone;
  final bool enabled;
  final ValueChanged<String> onTimezonePicked;

  /// The currency is fixed (the space has recorded money); the caller says
  /// why.
  final bool currencyLocked;

  /// Whether the two stand side by side where the window is wider than a
  /// phone and both labels are read whole.
  final bool beside;

  bool get _currencyOpen => enabled && !currencyLocked;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final currencyField =
      // #711 — a PICKER, not a text field. The field
      // accepted `EURO` and shipped it to invoices; this
      // offers the codes the app can format, each with its
      // symbol, and the row refuses anything else (0132).
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: currency,
        // Re-keyed on the code, so a country pick that re-defaults the
        // controller shows up: a form field only reads initialValue once.
        builder: (context, value, _) => KeyedSubtree(
          key: ValueKey('workspace-currency-${value.text}'),
          child: AppDropdownField<String>(
            key: const Key('workspaceSettingsCurrency'),
            label: l10n.workspaceCurrencyLabel,
            // #4078 — the helper wraps, whole, on a phone.
            helper: l10n.workspaceSettingsCurrencyHelper,
            value: Currencies.selectable.contains(currency.text) ? currency.text : null,
            items: [
              for (final code in Currencies.selectable)
                (
                  code,
                  '$code · ${moneyFormat(code, locale: Localizations.maybeLocaleOf(context)?.toString()).currencySymbol}',
                ),
            ],
            onChanged: !_currencyOpen
                ? null
                : (code) {
                    if (code != null) currency.text = code;
                  },
            validator: (value) => value == null ? l10n.taxRefRequired : null,
          ),
        ),
      );
      // #711 — searchable over the IANA database the clock
      // installs from. `Europe/Pairs` used to save fine and
      // silently fall every booking window back to the
      // device clock.
    final timezoneField = AppTextField(
        key: const Key('workspaceSettingsTimezone'),
        controller: timezone,
        label: l10n.workspaceTimezoneLabel,
        enabled: enabled,
        readOnly: true, // field-locked: the zone is picked from the list, never typed
        onTap: () async {
          final picked = await showTimeZonePicker(
            context,
            current: timezone.text,
            now: ref.read(clockProvider).now(),
          );
          if (picked != null) onTimezonePicked(picked);
        },
        action: const Icon(Icons.search),
        validator: (value) => TimeZones.isKnown(value?.trim() ?? '')
            ? null
            : (l10n.workspaceTimezoneUnknown),
      );
    if (!beside) return Column(children: [currencyField, const SizedBox(height: 12), timezoneField]);
    return FieldPair(
      first: currencyField,
      second: timezoneField,
      labels: (l10n.workspaceCurrencyLabel, l10n.workspaceTimezoneLabel),
      stackedOnPhone: true,
    );
  }
}
