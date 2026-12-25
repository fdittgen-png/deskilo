// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/dictionary_labels.dart';
import '../../domain/setup_journey.dart';
import '../../domain/setup_levels.dart';
import '../../domain/workspace_feature.dart';
import 'setup_needs_first.dart';

/// One collapsible group of the setup questions (#3317): each question with
/// a business example (#3283), its yes/no switch and its "Not sure yet".
/// The group names its unresolved questions while folded; [controller]
/// unfolds it and [focusOf] gives each question's switch its focus, so the
/// error summary can take the owner to the first open one.
class SetupQuestionGroup extends StatelessWidget {
  const SetupQuestionGroup({
    super.key,
    required this.id,
    required this.title,
    required this.questions,
    required this.answers,
    required this.unknown,
    required this.busy,
    required this.controller,
    required this.focusOf,
    required this.onAnswer,
    this.open = false,
    this.sources = const {},
    this.neededFirst = const {},
  });

  /// What the addition behind a question answered yes needs before it can come, by question.
  final Map<String, List<WorkspaceFeature>> neededFirst;

  /// #3703 -- where each answer came from: an answer not said by the owner says so under its switch.
  final Map<String, SetupAnswerSource> sources;

  final SetupQuestionArea id;
  final String title;
  final List<String> questions;
  final SetupAnswers answers;
  final Set<String> unknown;
  final bool busy;
  final bool open;
  final ExpansibleController controller;
  final FocusNode Function(String question) focusOf;

  /// An answer, or "Not sure yet" when [unknown] is true.
  final void Function(String question, {required bool yes, bool unknown})
  onAnswer;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Card(
      child: ExpansionTile(
        key: ValueKey('setup-questions-${id.name}'),
        controller: controller,
        initiallyExpanded: open,
        title: Text(title),
        leading: Icon(switch (id) {
          SetupQuestionArea.bookings => Icons.calendar_month_outlined,
          SetupQuestionArea.money => Icons.payments_outlined,
          SetupQuestionArea.operations => Icons.settings_outlined,
        }),
        subtitle: questions.any(unknown.contains)
            ? Text(
                questions
                    .where(unknown.contains)
                    .map(l10n.setupQuestion)
                    .join(' · '),
              )
            : null,
        childrenPadding: AppSpacing.mdAll,
        // the short lines under a question start where it does, also on a wide screen
        expandedCrossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final key in questions) ...[
            SwitchListTile(
              key: ValueKey('setup-question-$key'),
              focusNode: focusOf(key),
              contentPadding: EdgeInsets.zero,
              title: Text(l10n.setupQuestion(key)),
              value: answers[key],
              onChanged: busy ? null : (v) => onAnswer(key, yes: v),
              // #3283 — the question in business terms, with an example.
              subtitle: Text(
                unknown.contains(key)
                    ? l10n.setupAnswerUnknown
                    : l10n.businessExample(key),
                key: ValueKey('setup-question-$key-example'),
              ),
            ),
            // #3703 — an answer the owner did not say says where it came from, until they confirm or change it.
            if (switch (sources[key]) {
              SetupAnswerSource.inferred => l10n.setupAnswerSourceInferred,
              SetupAnswerSource.earlier => l10n.setupAnswerSourceEarlier,
              SetupAnswerSource.kind => l10n.setupAnswerSourceKind,
              SetupAnswerSource.record => l10n.setupAnswerSourceRecord,
              _ => null,
            } case final from? when !unknown.contains(key))
              Text(
                from,
                key: ValueKey('setup-question-$key-source'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            if (neededFirst[key] case final missing?)
              Text(
                setupNeedsFirst(l10n, missing),
                key: ValueKey('setup-question-$key-needs'),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            // #3076 — the third answer: the safe level, and what stays there.
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilterChip(
                key: ValueKey('setup-question-$key-unknown'),
                label: Semantics(
                  label: l10n.setupChoicesQuestionUnknown(l10n.setupQuestion(key)),
                  excludeSemantics: true,
                  child: Text(l10n.setupAnswerUnknown),
                ),
                selected: unknown.contains(key),
                tooltip: l10n.setupChoicesQuestionUnknown(l10n.setupQuestion(key)),
                onSelected: busy
                    ? null
                    : (on) => onAnswer(key, yes: answers[key], unknown: on),
              ),
            ),
            if (unknown.contains(key))
              Text(
                l10n.setupChoicesNeedsDecision,
                key: ValueKey('setup-question-$key-note'),
              ),
          ],
        ],
      ),
    );
  }
}
