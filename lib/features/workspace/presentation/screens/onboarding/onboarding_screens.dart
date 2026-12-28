// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The screens of the creation, for what the person has said so far. Pure Dart.

import '../../../domain/business_start_draft.dart';

/// One screen of the creation.
enum OnboardingScreenId {
  /// The name.
  name,

  /// The country, the currency, the time zone, the test space.
  where,

  /// "What do you do?"
  kind,

  /// "How do you work?"
  work,

  /// What it starts from: a plan of the places, a ready-made configuration, or nothing.
  plan,

  /// What will be created.
  confirm,
}

/// The screens of the business in [draft] at [place], in their order: the questions only where one is left to ask, the
/// start only where places are booked or [readyMade] says that there is a configuration for the kind. On an enrolled host ([hosted]) only the name and the place are asked: the kinds and
/// the plans of this server are not the host's.
List<OnboardingScreenId> onboardingScreensOf(BusinessStartDraft draft, StartPlace place,
    {required bool hosted, bool readyMade = false}) => [
  OnboardingScreenId.name,
  OnboardingScreenId.where,
  if (!hosted) ...[
    OnboardingScreenId.kind,
    if (draft.questionsIn(place).isNotEmpty) OnboardingScreenId.work,
    if (readyMade || startsWithPlaces(draft, place)) OnboardingScreenId.plan,
  ],
  OnboardingScreenId.confirm,
];

/// Whether the business in [draft] at [place] books places, so that it starts from a plan.
bool startsWithPlaces(BusinessStartDraft draft, StartPlace place) => draft.answersIn(place).yes.contains('books_places');

/// Whether the number of screens is known: the kind decides how many there are.
bool onboardingScreensCounted(BusinessStartDraft draft, {required bool hosted}) => hosted || draft.kind != null;
