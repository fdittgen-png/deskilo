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

  /// The plan of the places.
  plan,

  /// What will be created.
  confirm,
}

/// The screens of the business in [draft] at [place], in their order: the questions only where one is left to ask, the
/// plan only where places are booked. On an enrolled host ([hosted]) only the name and the place are asked: the kinds and
/// the plans of this server are not the host's.
List<OnboardingScreenId> onboardingScreensOf(BusinessStartDraft draft, StartPlace place, {required bool hosted}) => [
  OnboardingScreenId.name,
  OnboardingScreenId.where,
  if (!hosted) ...[
    OnboardingScreenId.kind,
    if (draft.questionsIn(place).isNotEmpty) OnboardingScreenId.work,
    if (draft.answersIn(place).yes.contains('books_places')) OnboardingScreenId.plan,
  ],
  OnboardingScreenId.confirm,
];

/// Whether the number of screens is known: the kind decides how many there are.
bool onboardingScreensCounted(BusinessStartDraft draft, {required bool hosted}) => hosted || draft.kind != null;
