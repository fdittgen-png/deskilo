// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "How do you work?" The questions a business of this kind is asked before it exists, filled in with its usual answers. What
// an answer decides is worked out by the draft; this only shows it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';

import '../../../../../core/i18n/format_controller.dart';
import '../../../../../core/l10n/context_l10n.dart';
import '../../../../../core/theme/app_spacing.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../../../l10n/dictionary_labels.dart';
import '../../../domain/business_start_draft.dart';
import '../../../domain/setup_question.dart';

/// The usual one of [rates] as the reader writes it ("20 %"); null where there is none.
String? usualRateText(BuildContext context, List<VatRate> rates) {
  final usual = rates.where((r) => r.isDefault).firstOrNull ?? rates.firstOrNull;
  return usual == null ? null : appFormatOf(context).ratePercent(usual.percent);
}

/// The screen of the questions.
class OnboardingWorkStep extends StatelessWidget {
  const OnboardingWorkStep({
    required this.draft,
    required this.place,
    required this.rates,
    required this.onDraft,
    super.key,
  });

  final BusinessStartDraft draft;
  final StartPlace place;

  /// The usual VAT rates of the country.
  final List<VatRate> rates;
  final ValueChanged<BusinessStartDraft> onDraft;

  /// "usual for a studio" under a yes to [q] the person has not given by hand. Under a no it would read as if yes were the
  /// usual answer.
  String? _usual(AppLocalizations l10n, SetupQuestion q, {required bool yes}) => !yes || draft.given.containsKey(q.id)
      ? null
      : l10n.onboardingUsualFor(draft.kinds.firstWhere(q.firstAskedOf.contains, orElse: () => draft.kind!).code);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final titles = Theme.of(context).textTheme.titleSmall;
    final yes = draft.answersIn(place).yes;
    final topics = draft.questionsIn(place);
    final first = topics.values.firstOrNull?.firstOrNull;
    // One answer: a box in a list, a switch alone; under it what is usual, or the example.
    Widget answer(SetupQuestion q, {required bool box}) {
      void change({required bool on}) => onDraft(draft.withAnswer(q.id, yes: on));
      final usual = _usual(l10n, q, yes: yes.contains(q.id));
      final under = Text(
        usual ?? l10n.businessExample(q.id),
        key: ValueKey('setup-question-${q.id}-${usual == null ? 'example' : 'source'}'),
      );
      final title = Text(l10n.setupQuestion(q.id));
      return box
          ? CheckboxListTile(
              key: ValueKey('setup-question-${q.id}'),
              autofocus: q == first,
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: title,
              subtitle: under,
              value: yes.contains(q.id),
              onChanged: (on) => change(on: on ?? false),
            )
          : SwitchListTile(
              key: ValueKey('setup-question-${q.id}'),
              autofocus: q == first,
              contentPadding: EdgeInsets.zero,
              title: title,
              subtitle: under,
              value: yes.contains(q.id),
              onChanged: (on) => change(on: on),
            );
    }

    return Column(
      key: const ValueKey('onboarding-work'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: AppSpacing.sm,
      children: [
        Text(l10n.onboardingWorkIntro),
        for (final MapEntry(key: topic, value: questions) in topics.entries)
          if (topic.isList)
            Semantics(
              container: true,
              explicitChildNodes: true,
              child: Column(
                key: ValueKey('onboarding-topic-${topic.name}'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: AppSpacing.sm),
                  Semantics(
                    header: true,
                    child: Text(
                      topic == StartTopic.buyers ? l10n.onboardingWhoBuys : l10n.onboardingOrdersProjects,
                      style: titles,
                    ),
                  ),
                  for (final q in questions) answer(q, box: true),
                ],
              ),
            )
          else
            for (final q in questions) answer(q, box: false),
        if (topics.containsKey(StartTopic.vat) && yes.contains(StartTopic.vat.questions.single))
          if (usualRateText(context, rates) case final rate?)
            Semantics(
              liveRegion: true,
              child: Text(l10n.onboardingRateBecomesUsual(rate), key: const ValueKey('onboarding-vat-rate')),
            ),
      ],
    );
  }
}
