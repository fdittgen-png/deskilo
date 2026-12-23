// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A recording may hold more steps than a guide takes. The person is told how
// many there are and chooses; the recording itself stays as it is.
import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../guide_host/guide_step_text.dart';

/// [guide] as it is when a guide can hold its steps, else with the steps the
/// person chooses. Null when they decide against it.
Future<TaskGuide?> guideWithinLimit(
  BuildContext context,
  TaskGuide guide, {
  GuideLimits limits = const GuideLimits(),
}) async {
  if (guide.steps.length <= limits.maxSteps) return guide;
  final chosen = await showAppDialog<Set<String>>(
    context: context,
    builder: (_) => _ChooseSteps(guide: guide, max: limits.maxSteps),
  );
  if (chosen == null) return null;
  return TaskGuide(
    actionContractVersion: guide.actionContractVersion,
    title: guide.title,
    sourceDigest: guide.sourceDigest,
    steps: [
      for (final step in guide.steps)
        if (chosen.contains(step.id)) step,
    ],
  );
}

/// The list of all steps, the first ones chosen as far as a guide goes.
class _ChooseSteps extends StatefulWidget {
  const _ChooseSteps({required this.guide, required this.max});

  final TaskGuide guide;
  final int max;

  @override
  State<_ChooseSteps> createState() => _ChooseStepsState();
}

class _ChooseStepsState extends State<_ChooseSteps> {
  late final Set<String> _chosen = {
    for (final step in widget.guide.steps.take(widget.max)) step.id,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final steps = widget.guide.steps;
    final fits = _chosen.isNotEmpty && _chosen.length <= widget.max;
    return AlertDialog(
      key: const ValueKey('guide-steps-choose'),
      title: Text(l10n.guideStepsChooseTitle),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.guideStepsTooMany(steps.length, widget.max)),
            const SizedBox(height: AppSpacing.sm),
            Text(
              l10n.guideStepsChosen(_chosen.length),
              key: const ValueKey('guide-steps-count'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            TextButton(
              key: const ValueKey('guide-steps-none'),
              onPressed: _chosen.isEmpty
                  ? null
                  : () => setState(_chosen.clear),
              child: Text(l10n.guideStepsNone),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: steps.length,
                itemBuilder: (context, i) => CheckboxListTile(
                  key: ValueKey('guide-steps-${steps[i].id}'),
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _chosen.contains(steps[i].id),
                  title: Text('${i + 1}. ${guideStepText(l10n, steps[i])}'),
                  subtitle: switch (steps[i].destination) {
                    final page? => Text(guideDestinationLabel(l10n, page)),
                    null => null,
                  },
                  onChanged: (on) => setState(
                    () => on ?? false
                        ? _chosen.add(steps[i].id)
                        : _chosen.remove(steps[i].id),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('guide-steps-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('guide-steps-take'),
          onPressed: fits ? () => Navigator.of(context).pop(_chosen) : null,
          child: Text(l10n.guideStepsTake),
        ),
      ],
    );
  }
}
