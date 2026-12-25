// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the answers to the setup questions would change, worked out in one place for the setup page and the tests: the
// questions shown, the answers given now, the levels they call for, the additions they ask for or take out, and the
// features that switch. An answer that says what the page opened with changes nothing. Pure Dart.
import 'known_business_kind.dart';
import 'setup_candidate.dart';
import 'setup_journey.dart';
import 'setup_level_change.dart';
import 'setup_levels.dart';
import 'setup_opening.dart';
import 'workspace_feature.dart';

/// What the owner did on the page beside the answers themselves: the questions [confirmed] with the answer they opened
/// with, the [levels] and [additions] set by hand, and with [everything] the way back from those, every process at its
/// recommendation.
typedef SetupByHand = ({
  Set<String> confirmed,
  Map<SetupProcess, String> levels,
  Map<String, bool> additions,
  bool everything,
});

/// What [planSetupAnswers] works out.
class SetupAnswerPlan {
  const SetupAnswerPlan({
    required this.shown,
    required this.answers,
    required this.recommended,
    required this.vector,
    required this.held,
    required this.requested,
    required this.suggested,
    required this.change,
    required this.gaps,
  });

  /// The questions this business sees, in the order they are asked.
  final List<SetupQuestion> shown;

  /// The answers as they count: one that makes no sense without another is a no.
  final SetupAnswers answers;

  /// Whether people book a place with this business.
  bool get booksPlaces => answers.yes.contains('books_places');

  /// The level each process would have by the answers alone, with its reason.
  final Map<SetupProcess, SetupRecommendation> recommended;

  /// The level each process moves to or stays at.
  final SetupLevelVector vector;

  /// The levels kept up because another level needs them.
  final Map<SetupProcess, ({SetupProcess by, String level})> held;

  /// The additions switched on or off, by an answer or by hand; the hand wins.
  final Map<String, bool> requested;

  /// The additions that fit the answers and wait for the owner's own switch.
  final Set<String> suggested;

  /// The features that would switch.
  final SetupLevelChange change;

  /// What the levels would lack that they do not lack today.
  final List<String> gaps;

  /// The ids of the [shown] questions by the group they unfold in; a group without one is left out.
  Map<SetupQuestionArea, List<String>> get shownByArea => {
    for (final area in SetupQuestionArea.values)
      if (shown.any((q) => q.area == area))
        area: [
          for (final q in shown)
            if (q.area == area) q.id,
        ],
  };

  /// What the addition behind a question answered yes needs before it can come, by the question's id; a question whose
  /// addition can come is not in it.
  Map<String, List<WorkspaceFeature>> get neededFirst => {
    for (final q in shown)
      if (answers[q.id])
        for (final id in q.brings) q.id: ?change.conflicts[id],
  };
}

/// The questions in [touched] whose answer counts as given although it is the one the page opened with: no feature says
/// it, and until now it was only the usual answer or left open ([unknown] is still open).
Set<String> confirmedSetupAnswers(SetupOpening opening, {required Set<String> touched, required Set<String> unknown}) => {
  for (final id in touched)
    if (setupQuestionOf(id) case final q?
        when !unknown.contains(id) &&
            q.standsFor == null &&
            const {SetupAnswerSource.kind, SetupAnswerSource.undecided}.contains(opening.sources[id]))
      id,
};

/// The processes [given] answers work out again, and of these the ones they lower. A yes works a process out only when
/// it calls for more than the business has there; a no only when the answers together now call for less.
({Set<SetupProcess> again, Set<SetupProcess> lowered}) _workedOut({
  required SetupLevelVector current,
  required Map<SetupProcess, SetupRecommendation> before,
  required Map<SetupProcess, SetupRecommendation> after,
  required Iterable<String> givenYes,
}) {
  int rank(SetupProcess p, String? level) => setupLevelRank(p, level);
  final lowered = {
    for (final p in SetupProcess.values)
      if (rank(p, after[p]!.level) < rank(p, before[p]!.level)) p,
  };
  return (
    again: {
      ...lowered,
      for (final q in givenYes)
        for (final MapEntry(key: p, value: level) in setupLevelsNaming(q).entries)
          if (rank(p, level) > rank(p, current[p])) p,
    },
    lowered: lowered,
  );
}

/// What [answers] change for a business with the [stored] features that opened with [opening].
///
/// [byHand] is what the owner did beside the answers; a level or an addition set by hand wins over them.
SetupAnswerPlan planSetupAnswers({
  required Set<WorkspaceFeature> stored,
  required SetupOpening opening,
  required SetupAnswers answers,
  required Set<KnownBusinessKind>? kinds,
  String? country,
  SetupByHand byHand = (confirmed: const {}, levels: const {}, additions: const {}, everything: false),
}) {
  final now = answers.settled;
  final before = opening.answers.settled;
  final given = {
    for (final q in setupQuestionTable)
      if (now[q.id] != before[q.id] || byHand.confirmed.contains(q.id)) q,
  };
  final current = currentSetupLevels(stored, country: country);
  final recommended = recommendSetupLevels(now);
  final (:again, :lowered) = _workedOut(
    current: current,
    before: recommendSetupLevels(before),
    after: recommended,
    givenYes: [
      for (final q in given)
        if (now[q.id]) q.id,
    ],
  );
  final (:vector, :held) = setupCandidate(
    current: current,
    recommended: recommended,
    chosen: byHand.levels,
    recompute: byHand.everything ? {...SetupProcess.values} : again,
  );
  final fitting = recommendSetupAdditions(now, vector);
  final requested = {
    for (final q in given)
      for (final id in q.brings)
        if (!now[q.id] || fitting.asked.contains(id)) id: now[q.id],
    if (byHand.everything)
      for (final id in fitting.asked) id: true,
    ...byHand.additions,
  };
  return SetupAnswerPlan(
    shown: shownSetupQuestions(
      answers: now,
      opening: opening.answers,
      stored: stored,
      kinds: kinds,
      country: country,
    ),
    answers: now,
    recommended: recommended,
    vector: vector,
    held: held,
    requested: requested,
    suggested: {...fitting.suggested, ...fitting.asked},
    change: planSetupLevels(
      stored: stored,
      current: current,
      chosen: vector,
      country: country,
      additions: requested,
      lowered: {
        for (final p in lowered)
          if (!byHand.levels.containsKey(p) && !held.containsKey(p)) p,
      },
    ),
    gaps: setupChangeGaps(current: current, vector: vector),
  );
}
