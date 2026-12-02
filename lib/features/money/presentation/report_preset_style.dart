// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the looks every document ships (#480), as named values: the band
// builders switch on the look, never on its id.
import '../../../l10n/app_localizations.dart';

/// The four looks, in the order offered. The FIRST is the built-in default
/// the uncustomized document renders with.
enum ReportPresetStyle { classic, simple, verbose, formal }

/// The name of [style] in the preset menu.
String reportPresetName(ReportPresetStyle style, AppLocalizations l10n) => switch (style) {
      ReportPresetStyle.classic => l10n.reportPresetClassic,
      ReportPresetStyle.simple => l10n.reportPresetSimple,
      ReportPresetStyle.verbose => l10n.reportPresetVerbose,
      ReportPresetStyle.formal => l10n.reportPresetFormalLetter,
    };
