// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a module says on its tile of the Overview where its title and its bare figure are not enough.
import '../../../../l10n/app_localizations.dart';
import '../../domain/bi_result.dart';

/// The face of one tile; what is null is said as every other tile says it.
class BiTileFace {
  const BiTileFace({this.label, this.figure, this.lines = const []});

  /// A label that names its own time ("next 7 days"): the tile then does not say "This month".
  final String? label;

  /// The figure in words ("14 of 48"); null shows the module's value.
  final String? figure;

  /// What belongs to the figure, one line each and never cut.
  final List<String> lines;
}

/// Builds the face from the figure read.
typedef BiTileFaceOf = BiTileFace Function(BiMeasure m, AppLocalizations l10n, String locale);
