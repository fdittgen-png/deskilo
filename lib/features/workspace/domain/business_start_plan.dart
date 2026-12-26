// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a draft of a new business comes to: the functions that work in it and those that do not, its answers with their
// levels, and the one value the creation sends. The answers are weighed as on the setup's page of levels, by the same
// function, against what the kind itself proposes. Pure Dart.

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:meta/meta.dart';

import 'business_kind.dart';
import 'business_kind_choice.dart';
import 'business_start.dart';
import 'business_start_draft.dart';
import 'known_business_kind.dart';
import 'setup_answer_plan.dart';
import 'setup_journey.dart';
import 'setup_levels.dart';
import 'setup_opening.dart';
import 'workspace.dart';
import 'workspace_feature.dart';
import 'workspace_process.dart';

/// What will be created from a draft.
@immutable
class BusinessStartPlan {
  const BusinessStartPlan({
    required this.start,
    required this.comesOn,
    required this.staysOff,
    required this.answered,
  });

  /// The value the creation sends.
  final BusinessStart start;

  /// The functions that work because of the answers and the kind: what was answered yes first, then what the kind names,
  /// then what these bring with them.
  final List<WorkspaceFeature> comesOn;

  /// The functions a business usually has or was asked about and this one goes without: what was answered no first, then
  /// each function before the ones that only go with it.
  final List<WorkspaceFeature> staysOff;

  /// The functions of both lists that come from an answer: what "How do you work?" asked, or the kind decided there. Each
  /// list begins with them; every other function is there because these or the kind bring it, and nobody spoke about it.
  final Set<WorkspaceFeature> answered;
}

/// What [draft] comes to in [place], by the [kinds] as the server knows them now. The [rates] are the country's usual
/// ones; a business registered for VAT starts with them. The draft names a kind the server has.
BusinessStartPlan planBusinessStart(
  BusinessStartDraft draft, {
  required StartPlace place,
  required List<BusinessKind> kinds,
  required List<VatRate> rates,
}) {
  final country = place.country;
  final choice = BusinessKindChoice(
    kinds,
    Workspace(id: '', name: '', countryCode: country, currencyCode: '', timezone: '', inviteCode: ''),
    kind: draft.kind!.code,
    more: [for (final k in draft.moreKinds) k.code],
    shopType: draft.shopType,
  );
  final stored = resolveEnabledFeatures(choice.flags);
  final asked = draft.askedIn(place);
  final answers = draft.answersIn(place);
  final ofKind = {
    for (final q in setupQuestionTable)
      if (q.askedOf.any(draft.kinds.contains)) q.id,
  };
  final plan = planSetupAnswers(
    stored: stored,
    opening: setupOpeningOf(saved: null, stored: stored, kinds: draft.kinds, country: country),
    answers: answers,
    kinds: draft.kinds,
    country: country,
    // Nothing is stored yet: every answer counts as given now, also one that says what the kind proposed.
    byHand: (confirmed: ofKind, levels: const {}, additions: const {}, everything: false),
  );
  final flags = {...choice.flags, ...plan.change.flags};
  final works = effectiveFeatures(resolveEnabledFeatures(flags), country: country);
  final chosen = choice.chosen;
  final yes = plan.answers.yes;
  final worksAnswered = _functionsOf(yes).where(works.contains).toSet();
  final restsAnswered = _functionsOf(asked.difference(yes)).toSet().difference(works);
  return BusinessStartPlan(
    start: BusinessStart(
      kind: ReviewedKind(
        kind: chosen.code,
        moreKinds: choice.moreKinds,
        version: chosen.profileVersion,
        digest: chosen.profileDigest,
      ),
      flags: flags,
      shopType: choice.isShop ? draft.shopType : null,
      setup: SetupProfile(
        answers: plan.answers,
        levels: plan.vector,
        provenance: _sourcesOf(ofKind, byOwner: asked.intersection(draft.given.keys.toSet())),
      ),
      tax: asked.contains('vat_registered') ? _taxOf(draft.kind!, rates, charges: answers.yes.contains('vat_registered')) : null,
    ),
    comesOn: _comesOn(
      works,
      answered: worksAnswered,
      yes: yes,
      kinds: kinds.where((k) => draft.kinds.any((of) => of.code == k.code)),
    ),
    staysOff: _staysOff(works, answered: restsAnswered),
    answered: {...worksAnswered, ...restsAnswered},
  );
}

/// The functions a business of [draft] has on its first day when nobody answers its questions otherwise: what every new
/// business starts with, and what the creation adds for its kinds. [withTwin]: it was created with its test side.
Set<WorkspaceFeature> startFeaturesOf(
  BusinessStartDraft draft, {
  required StartPlace place,
  required List<BusinessKind> kinds,
  bool withTwin = false,
}) => resolveEnabledFeatures({
  ...defaultFeatureFlagsForNewWorkspace(withTwin: withTwin),
  // the rates only say what the business charges, never which function is on
  ...planBusinessStart(draft, place: place, kinds: kinds, rates: const []).start.flags,
});

/// The place in VAT of a business of [kind] that said whether it [charges] VAT, with the [rates] it then charges. Nobody
/// is asked for the reason here: without VAT the usual one of its kind stands until the step for the legal details.
BusinessStartTax _taxOf(KnownBusinessKind kind, List<VatRate> rates, {required bool charges}) => switch (kind) {
  _ when charges => BusinessStartTax.registered(rates),
  KnownBusinessKind.association => const BusinessStartTax.outsideVat(),
  _ => const BusinessStartTax.smallBusiness(),
};

/// Who said each answer: the owner those in [byOwner], the kind the other ones of [questions].
SetupProvenance _sourcesOf(Set<String> questions, {required Set<String> byOwner}) => SetupProvenance(
  answerSources: {
    for (final id in questions) id: byOwner.contains(id) ? SetupAnswerSource.owner : SetupAnswerSource.kind,
  },
  levelSources: {for (final p in SetupProcess.values) p: SetupLevelSource.recommendation},
  catalogueVersion: setupCatalogueVersion,
);

/// What every business has before it says anything.
final Set<WorkspaceFeature> _usual = effectiveFeatures(resolveEnabledFeatures(const {}));

/// The functions the [questions] stand for, in the order "How do you work?" asks them; one that page never asks has none.
Iterable<WorkspaceFeature> _functionsOf(Set<String> questions) => [
  for (final topic in StartTopic.values)
    for (final id in topic.questions)
      if (questions.contains(id)) ?setupQuestionOf(id)?.standsFor,
];

/// The functions of [works] that are there because of the answers [yes] and the [kinds]: the [answered] ones first, the
/// others in the order they are named.
List<WorkspaceFeature> _comesOn(
  Set<WorkspaceFeature> works, {
  required Set<WorkspaceFeature> answered,
  required Set<String> yes,
  required Iterable<BusinessKind> kinds,
}) {
  final byKey = WorkspaceFeature.values.asNameMap();
  final named = [
    ...answered,
    for (final id in yes) ?setupQuestionOf(id)?.standsFor,
    for (final k in kinds)
      for (final key in k.profile.keys)
        if (k.profile[key] ?? false) ?byKey[key],
    ...featureManifest.keys.where((f) => !_usual.contains(f)),
  ];
  final hidden = hiddenCapabilities(works);
  return named.where((f) => works.contains(f) && !hidden.containsKey(f)).toSet().toList();
}

/// The functions that are not in [works] although a business usually has them or was asked about them: the [answered] ones
/// first, the others in the order they are named.
List<WorkspaceFeature> _staysOff(Set<WorkspaceFeature> works, {required Set<WorkspaceFeature> answered}) {
  final without = _usual.difference(works);
  final named = [
    ...answered,
    ...without.where((f) => !requirementChain(f).any(without.contains)),
    ...without,
  ];
  final hidden = hiddenCapabilities(works);
  return named.where((f) => !works.contains(f) && !hidden.containsKey(f)).toSet().toList();
}
