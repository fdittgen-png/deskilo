// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation wizard's second step: the country, the currency and time zone it suggests, and the kind of
// workspace (#917/#1636: one test workspace until its owner chooses otherwise). #4746 -- apart from the
// onboarding screen's state.
import 'package:flutter/material.dart';

import '../../../../../core/theme/app_spacing.dart';
import '../../../application/creation_intent.dart';
import '../../widgets/onboarding_creation.dart';
import 'onboarding_country_field.dart';

class OnboardingWhereStep extends StatelessWidget {
  const OnboardingWhereStep({
    super.key,
    required this.countryCode,
    required this.onCountry,
    required this.countryFocus,
    required this.place,
    required this.shape,
    required this.onShape,
  });

  final String countryCode;
  final ValueChanged<String> onCountry;

  /// The focus the wizard moves to the country, the first field.
  final FocusNode countryFocus;

  /// The currency and the time zone, each with the focus the wizard moves to it.
  final ({TextEditingController currency, FocusNode currencyFocus, TextEditingController timezone, FocusNode timezoneFocus})
      place;
  final CreationShape shape;

  /// Null while busy: the kind cannot change.
  final ValueChanged<CreationShape>? onShape;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // recorder-key-exempt: a section, not a control; its lookup carries the key
          OnboardingCountryField(countryCode: countryCode, onChanged: onCountry, focusNode: countryFocus),
          const SizedBox(height: AppSpacing.md),
          PlaceFields(
            currency: place.currency,
            currencyFocus: place.currencyFocus,
            timezone: place.timezone,
            timezoneFocus: place.timezoneFocus,
          ),
          const SizedBox(height: AppSpacing.md),
          CreationShapeSelector(
            key: const ValueKey('onboarding-creation-shape-selector'),
            value: shape,
            enabled: onShape != null,
            onChanged: (s) => onShape?.call(s),
          ),
        ],
      );
}
