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

/// The names of the categories a kind of activity starts with, by their key in the registry.
final Map<String, String Function(AppLocalizations l)> _starters = {
  'beginners': (l) => l.sessionStarterBeginners,
  'intermediate': (l) => l.sessionStarterIntermediate,
  'conversation': (l) => l.sessionStarterConversation,
  'exam_preparation': (l) => l.sessionStarterExamPreparation,
  'homework_help': (l) => l.sessionStarterHomeworkHelp,
  'catching_up': (l) => l.sessionStarterCatchingUp,
  'piano': (l) => l.sessionStarterPiano,
  'guitar': (l) => l.sessionStarterGuitar,
  'singing': (l) => l.sessionStarterSinging,
  'ballet': (l) => l.sessionStarterBallet,
  'modern': (l) => l.sessionStarterModern,
  'ballroom': (l) => l.sessionStarterBallroom,
  'children': (l) => l.sessionStarterChildren,
  'strength': (l) => l.sessionStarterStrength,
  'endurance': (l) => l.sessionStarterEndurance,
  'mobility': (l) => l.sessionStarterMobility,
  'advanced': (l) => l.sessionStarterAdvanced,
  'self_defence': (l) => l.sessionStarterSelfDefence,
  'drawing': (l) => l.sessionStarterDrawing,
  'painting': (l) => l.sessionStarterPainting,
  'pottery': (l) => l.sessionStarterPottery,
  'sewing': (l) => l.sessionStarterSewing,
  'basics': (l) => l.sessionStarterBasics,
  'baking': (l) => l.sessionStarterBaking,
  'world_cuisine': (l) => l.sessionStarterWorldCuisine,
  'road_signs': (l) => l.sessionStarterRoadSigns,
  'first_consultation': (l) => l.sessionStarterFirstConsultation,
  'individual': (l) => l.sessionStarterIndividual,
  'couples': (l) => l.sessionStarterCouples,
  'groups': (l) => l.sessionStarterGroups,
  'first_assessment': (l) => l.sessionStarterFirstAssessment,
  'manual_therapy': (l) => l.sessionStarterManualTherapy,
  'exercise_therapy': (l) => l.sessionStarterExerciseTherapy,
  'adults': (l) => l.sessionStarterAdults,
  'career': (l) => l.sessionStarterCareer,
  'personal': (l) => l.sessionStarterPersonal,
  'teams': (l) => l.sessionStarterTeams,
  'weight': (l) => l.sessionStarterWeight,
  'sports': (l) => l.sessionStarterSports,
  'follow_up': (l) => l.sessionStarterFollowUp,
  'haircut': (l) => l.sessionStarterHaircut,
  'colour': (l) => l.sessionStarterColour,
  'styling': (l) => l.sessionStarterStyling,
  'hair_care': (l) => l.sessionStarterHairCare,
  'face_care': (l) => l.sessionStarterFaceCare,
  'hair_removal': (l) => l.sessionStarterHairRemoval,
  'make_up': (l) => l.sessionStarterMakeUp,
  'manicure': (l) => l.sessionStarterManicure,
  'pedicure': (l) => l.sessionStarterPedicure,
  'nail_art': (l) => l.sessionStarterNailArt,
  'beard': (l) => l.sessionStarterBeard,
  'shave': (l) => l.sessionStarterShave,
  'classic': (l) => l.sessionStarterClassic,
  'relaxation': (l) => l.sessionStarterRelaxation,
};

/// The name of the starter category [key]; null for one this app has no name for.
String? starterCategoryName(AppLocalizations l10n, String key) => _starters[key]?.call(l10n);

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
