// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the building of an invoice line stands and who owes the VAT there.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import '../widgets/building_place_fields.dart';
import 'line_asks.dart';
import 'standalone_line_form.dart';

/// The place of the building the line at [index] is work on, with what the server asks about it.
class LinePlaceField extends ConsumerWidget {
  const LinePlaceField({super.key, required this.index, required this.form, required this.enabled, required this.onChanged});

  final int index;
  final StandaloneLineForm form;
  final bool enabled;

  /// Told after a choice is kept in [form].
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    return BuildingPlaceFields(
      key: ValueKey('standalone-line-$index-place'),
      keyPrefix: 'standalone-line-$index-place',
      home: ref.watch(currentWorkspaceProvider).settled?.countryCode ?? '',
      country: form.placeCountry,
      customerOwes: form.placeVatReviewed,
      countryError: form.ask(l, StandaloneLineFact.placeCountry),
      owesError: form.ask(l, StandaloneLineFact.placeVat) ?? form.ask(l, StandaloneLineFact.placeVatBuyer),
      enabled: enabled,
      onChanged: (country, {required owes}) {
        form
          ..placeCountry = country
          ..placeVatReviewed = owes;
        onChanged();
      },
    );
  }
}
