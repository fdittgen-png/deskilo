// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- how a unit of a line reads: the label the business gave it, else its symbol (km, kg, m²), else the app's word
// for a piece.
import '../../../../l10n/app_localizations.dart';
import '../../domain/standalone_invoice.dart' show lineUnitPiece, lineUnitSquareMetre;

String lineUnitName(AppLocalizations l10n, {required String code, String? label}) => label ?? switch (code) {
  lineUnitPiece => l10n.standaloneUnitPiece,
  lineUnitSquareMetre => 'm²',
  final c => c,
};
