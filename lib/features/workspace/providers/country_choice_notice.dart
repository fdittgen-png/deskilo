// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a country can do in this installation, drawn where a country is chosen (setup's country step, Add house). The
// workspace feature names the seam; the app fills it from the money feature, which owns the country coverage
// (lib/app/country_coverage_wiring.dart), so this feature imports none of it.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The notice for a country being chosen, given its code; null until the app gives one, and then nothing is drawn.
final countryChoiceNoticeProvider = Provider<Widget Function(String country)?>((ref) => null);
