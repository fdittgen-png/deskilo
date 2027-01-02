// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4442 -- how a unit of a line reads: the label the business gave it, else its symbol (km, kg, m²), else the app's word
// for a piece.
import 'package:flutter/material.dart';
import '../../../../core/format/decimal_input.dart' show parseDecimalInput;
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/line_unit.dart';
import '../../domain/standalone_invoice.dart'
    show
        lineUnitComposerHour,
        lineUnitDay,
        lineUnitFlatRate,
        lineUnitHour,
        lineUnitJob,
        lineUnitMonth,
        lineUnitPiece,
        lineUnitSession,
        lineUnitSquareMetre,
        lineUnitWeek,
        lineUnitYear;

String lineUnitName(AppLocalizations l10n, {required String code, String? label}) => label ?? switch (code) {
  lineUnitPiece => l10n.standaloneUnitPiece,
  lineUnitSquareMetre => 'm²',
  final c => c,
};

/// How a unit of a free line reads: the label the business gave it, or the one the line was saved with, else the app's
/// word for a time or a flat rate, else as any unit ([lineUnitName]).
String freeLineUnitName(AppLocalizations l10n, LineUnit unit) {
  final label = unit.label;
  if (label != null && label.isNotEmpty) return label;
  return switch (unit.code) {
    lineUnitHour || lineUnitComposerHour => l10n.standaloneUnitHour,
    lineUnitDay => l10n.roomOfferUnitDay,
    lineUnitWeek => l10n.spaceRentalUnitWeek,
    lineUnitMonth => l10n.spaceRentalUnitMonth,
    lineUnitYear => l10n.spaceRentalUnitYear,
    lineUnitFlatRate => l10n.standaloneUnitFlatRate,
    lineUnitSession => l10n.spaceRentalUnitSession,
    lineUnitJob => l10n.standaloneUnitJob,
    final code => lineUnitName(l10n, code: code),
  };
}

/// How many units a price is for, in words, from the [baseQuantity] of its line; null for the usual one.
String? linePriceBase(BuildContext context, String baseQuantity) {
  if (baseQuantity == '1') return null;
  final units = parseDecimalInput(baseQuantity, locale: 'en', grouping: false);
  return context.l10n.lineBaseQuantity(units ?? 0, units == null ? baseQuantity : appFormatOf(context).number(units));
}
