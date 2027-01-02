// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- the words of the units of measure: a unit's name (the business's own word, else the symbol every language shares,
// else the app's word for a piece), what a dimension is called, and the sentence under a field the app checks itself.
import '../../../l10n/app_localizations.dart';
import '../../money/presentation/standalone/line_unit_text.dart';
import '../domain/measure_unit_form.dart';
import '../domain/workspace_units.dart';

/// How a unit reads: the label the business gave it, else its symbol (km, kg, m²), else the app's word for a piece.
String measureUnitName(AppLocalizations l10n, WorkspaceUnit unit) => lineUnitName(l10n, code: unit.code, label: unit.label);

String measureDimensionText(AppLocalizations l10n, UnitDimension d) => switch (d) {
  UnitDimension.count => l10n.measureDimensionCount,
  UnitDimension.mass => l10n.measureDimensionMass,
  UnitDimension.volume => l10n.measureDimensionVolume,
  UnitDimension.length => l10n.measureDimensionLength,
  UnitDimension.area => l10n.measureDimensionArea,
  UnitDimension.time => l10n.measureDimensionTime,
  UnitDimension.package => l10n.measureDimensionPackage,
};

/// The sentence under the field a problem is on; [factorTyped] says whether the factor holds a text at all.
String measureUnitProblemText(AppLocalizations l10n, MeasureUnitField field, {bool factorTyped = true}) => switch (field) {
  MeasureUnitField.code => l10n.stockReasonCodeMalformed,
  MeasureUnitField.name => l10n.measureReasonName,
  MeasureUnitField.dimension => l10n.measureReasonDimension,
  MeasureUnitField.factor => factorTyped ? l10n.stockReasonOutOfRange : l10n.measureReasonFactorMissing,
  MeasureUnitField.unEceCode => l10n.measureReasonEce,
};
