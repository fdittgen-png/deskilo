// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The name of a kind of activity, as a business says it of itself, and the kinds in the order a list offers them.
import '../../../core/text/collation.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/session_variants.g.dart';
import 'business_kind_names.dart';

/// The names of the kinds of activity, by code. The three families are not among them: they have the name of their kind of
/// business.
final Map<String, String Function(AppLocalizations l)> _names = {
  'languages': (l) => l.sessionVariantNameLanguages,
  'tutoring': (l) => l.sessionVariantNameTutoring,
  'music': (l) => l.sessionVariantNameMusic,
  'dance': (l) => l.sessionVariantNameDance,
  'fitness': (l) => l.sessionVariantNameFitness,
  'martial_arts': (l) => l.sessionVariantNameMartialArts,
  'art_craft': (l) => l.sessionVariantNameArtCraft,
  'cooking': (l) => l.sessionVariantNameCooking,
  'driving_theory': (l) => l.sessionVariantNameDrivingTheory,
  'therapy': (l) => l.sessionVariantNameTherapy,
  'physiotherapy': (l) => l.sessionVariantNamePhysiotherapy,
  'osteopathy': (l) => l.sessionVariantNameOsteopathy,
  'coaching': (l) => l.sessionVariantNameCoaching,
  'nutrition': (l) => l.sessionVariantNameNutrition,
  'speech_therapy': (l) => l.sessionVariantNameSpeechTherapy,
  'hair': (l) => l.sessionVariantNameHair,
  'beauty': (l) => l.sessionVariantNameBeauty,
  'nails': (l) => l.sessionVariantNameNails,
  'barber': (l) => l.sessionVariantNameBarber,
  'massage': (l) => l.sessionVariantNameMassage,
};

/// The name of the kind of activity [code]; null for a kind this app has no name for.
String? sessionVariantName(AppLocalizations l10n, String code) =>
    _names[code]?.call(l10n) ?? (sessionVariants[code]?.family == code ? businessKindLabel(l10n, code) : null);

/// The kinds of activity a business chooses from, with their names: studio, practice and salon each followed by the kinds
/// that work like it, by name.
List<({String code, String name, String family})> sessionVariantChoices(AppLocalizations l10n) {
  final offered = [
    for (final MapEntry(key: code, value: v) in sessionVariants.entries)
      if (v.active)
        if (sessionVariantName(l10n, code) case final name?) (code: code, name: name, family: v.family),
  ];
  final families = [for (final MapEntry(key: code, value: v) in sessionVariants.entries) if (v.family == code) code];
  int rank(({String code, String name, String family}) v) => families.indexOf(v.family) * 2 + (v.code == v.family ? 0 : 1);
  return offered
    ..sort((a, b) => rank(a) != rank(b) ? rank(a).compareTo(rank(b)) : compareNames(a.name, b.name));
}
