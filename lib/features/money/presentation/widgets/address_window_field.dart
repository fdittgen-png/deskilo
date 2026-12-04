// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #869 — the owner's control over where the recipient is printed.
//
// It lives in its own file rather than in the template sheet because
// that sheet is at its length budget, and because the choice is about
// the SHEET the invoice is printed on, not about the bands: it applies
// whether or not the workspace writes its own template.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/address_window.dart';
import '../../providers/money_providers.dart';

/// Picks the window convention, with `null` meaning "follow the
/// country" — the option that must stay reachable, since the two
/// conventions put the address on opposite sides of the sheet and a
/// silent default would post half the invoices to the wrong window.
class AddressWindowField extends StatelessWidget {
  const AddressWindowField({
    super.key,
    required this.value,
    required this.onChanged,
    required this.countryCode,
    this.standIn,
  });

  final AddressWindow? value;
  final ValueChanged<AddressWindow?> onChanged;

  /// Shown in place of the choice while the stored window is not known: a
  /// choice offered then would show "follow the country" for a read that
  /// is in flight or failed.
  final Widget? standIn;

  /// Only used to name what "follow the country" resolves to right now,
  /// so the owner can see the effect without saving.
  final String countryCode;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final resolved = addressWindowForCountry(countryCode);
    String labelOf(AddressWindow window) => switch (window) {
          AddressWindow.left => l10n.addressWindowLeft,
          AddressWindow.right => l10n.addressWindowRight,
          AddressWindow.off => l10n.addressWindowOff,
        };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.addressWindowTitle,
            style: Theme.of(context).textTheme.titleSmall),
        const SizedBox(height: AppSpacing.xs),
        Text(
          l10n.addressWindowSubtitle,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: AppSpacing.sm),
        if (standIn != null)
          standIn!
        else
        DropdownButtonFormField<String>(
          key: const ValueKey('invoice-address-window'),
          // #1869 C — long window names overflowed a phone.
          isExpanded: true,
          initialValue: value == null ? '' : addressWindowWire(value!),
          items: [
            DropdownMenuItem(
              value: '',
              child: Text(
                l10n.titleDashDetail(
                  l10n.addressWindowCountry,
                  labelOf(resolved),
                ),
              ),
            ),
            for (final window in AddressWindow.values)
              DropdownMenuItem(
                value: addressWindowWire(window),
                child: Text(labelOf(window)),
              ),
          ],
          onChanged: (wire) => onChanged(
              wire == null || wire.isEmpty ? null : addressWindowFromWire(wire)),
        ),
      ],
    );
  }
}

/// The window of the stored invoice layout, with the person's own choice
/// over it once they made one.
///
/// [choice] is null until the person chooses, and the field then shows what
/// the layout's read answers, whenever it answers; while that read is in
/// flight or failed, its progress or its failure with Try again stands in
/// for the choice, so a window is only ever chosen over the one stored.
class StoredAddressWindowField extends ConsumerWidget {
  const StoredAddressWindowField({
    super.key,
    required this.choice,
    required this.onChanged,
    required this.countryCode,
  });

  final ({AddressWindow? window})? choice;
  final ValueChanged<AddressWindow?> onChanged;
  final String countryCode;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stored = ref.watch(invoicePdfTemplateProvider);
    return AddressWindowField(
      value: choice == null ? stored.value?.addressWindow : choice!.window,
      // recorder-key-exempt: handed on; the choice inside carries the key.
      onChanged: onChanged,
      countryCode: countryCode,
      standIn: readsStandIn(ref, [invoicePdfTemplateProvider]),
    );
  }
}
