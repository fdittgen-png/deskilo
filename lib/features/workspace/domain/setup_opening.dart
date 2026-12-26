// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the setup questions open with: what the business does today, as its features say; the confirmed VAT regime; what
// was answered before; and, where nothing says anything, what such a business usually answers. Each answer names its
// source. Opening changes nothing. Pure Dart.
import 'known_business_kind.dart';
import 'setup_journey.dart';
import 'setup_levels.dart';
import 'workspace_feature.dart';

/// The answers the questions open with and where each came from; a question without a source is asked for the first time.
typedef SetupOpening = ({SetupAnswers answers, Map<String, SetupAnswerSource> sources});

/// The opening answers of a business with the [stored] features in [country], of the [kinds] it said it is (null while it
/// never said one).
///
/// Where a feature stands for a question, that feature decides, whatever was [saved]: an answer from last month does not
/// deny what the business does today. A question the [saved] journey holds no answer to is still open: it gets the usual
/// answer of the kind like in a business that never saved one, and is nobody's no. A confirmed VAT regime
/// ([vatRegistered], null while none is confirmed) answers `vat_registered` from the record.
SetupOpening setupOpeningOf({
  required SetupJourney? saved,
  required Set<WorkspaceFeature> stored,
  required Set<KnownBusinessKind>? kinds,
  String? country,
  bool? vatRegistered,
}) {
  final yes = <String>{};
  final sources = <String, SetupAnswerSource>{};
  for (final q in setupQuestionTable) {
    final said = saved != null && saved.holds(q.id) ? saved : null;
    final (answer, source) = switch (q) {
      _ when q.id == 'vat_registered' && vatRegistered != null => (vatRegistered, SetupAnswerSource.record),
      _ when q.standsFor != null => _asStored(q, said, today: q.isDoneBy(stored, country: country)),
      _ when said != null => (said.answers[q.id], said.provenance.answerSource(q.id)),
      _ when kinds != null && q.usualYes.any(kinds.contains) => (true, SetupAnswerSource.kind),
      _ => (false, null),
    };
    if (answer) yes.add(q.id);
    if (source != null) sources[q.id] = source;
  }
  return (answers: SetupAnswers(yes), sources: sources);
}

/// The answer a feature gives to [q]: [today]. Its source is the [saved] one while that says the same, else the answer is
/// assumed from what the business does.
(bool, SetupAnswerSource?) _asStored(SetupQuestion q, SetupJourney? saved, {required bool today}) => (
  today,
  saved != null && saved.answers[q.id] == today
      ? saved.provenance.answerSource(q.id)
      : today || saved != null
      ? SetupAnswerSource.inferred
      : null,
);
