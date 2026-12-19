// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation wizard's country, by its localized name. #4746 -- apart from the onboarding screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/country/country_catalog.dart';
import '../../../../../core/i18n/country_names.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/ui/dropdown_field.dart';

class OnboardingCountryField extends StatelessWidget {
  const OnboardingCountryField({super.key, required this.countryCode, required this.onChanged});

  final String countryCode;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AppDropdownField<String>(
      key: const ValueKey('onboarding-workspace-country-label'),
      label: l10n.workspaceCountryLabel,
      // #5115 -- no suggestion, or one the catalogue does not list: none is chosen until the person picks one
      value: CountryCatalog.isKnown(countryCode) ? countryCode.toUpperCase() : null,
      items: [for (final country in CountryCatalog.countries) (country.code, localizedCountryName(l10n, country.code))],
      onChanged: (code) {
        if (code != null) onChanged(code);
      },
    );
  }
}
