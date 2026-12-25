// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation wizard's country: the country lookup over the countries a
// business may be based in, apart from the onboarding screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/country/country_catalog.dart';
import '../../../../../core/ui/country_field.dart';

/// The country of the business being created. The wizard keeps the chosen
/// code; this field shows it in the country lookup and reports each country
/// the person settles on through [onChanged].
class OnboardingCountryField extends StatefulWidget {
  const OnboardingCountryField({super.key, required this.countryCode, required this.onChanged, this.focusNode});

  /// The code the wizard holds: a suggestion, or the person's last pick.
  final String countryCode;

  /// Called with the code of each country the person settles on.
  final ValueChanged<String> onChanged;

  /// The focus the wizard moves to the field.
  final FocusNode? focusNode;

  @override
  State<OnboardingCountryField> createState() => _OnboardingCountryFieldState();
}

class _OnboardingCountryFieldState extends State<OnboardingCountryField> {
  late final TextEditingController _country = TextEditingController(text: _shownCode(widget.countryCode));

  /// The code the field starts from: none for a suggestion the catalogue does
  /// not list, so nothing is chosen until the person picks a country.
  static String _shownCode(String code) => CountryCatalog.isKnown(code) ? code.toUpperCase() : '';

  /// Follows the wizard when it changes its code (the suggested settings were
  /// taken), so the field never shows a country the wizard no longer holds.
  @override
  void didUpdateWidget(OnboardingCountryField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final code = _shownCode(widget.countryCode);
    if (widget.countryCode != oldWidget.countryCode && _country.text != code) _country.text = code;
  }

  @override
  void dispose() {
    _country.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CountryField(
        controller: _country,
        focusNode: widget.focusNode,
        textKey: const ValueKey('onboarding-workspace-country-label'),
        onPicked: widget.onChanged,
      );
}
