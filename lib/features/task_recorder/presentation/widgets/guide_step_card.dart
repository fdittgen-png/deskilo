// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One step of a guide in the editor, with everything its author can do to
// it, and the dialog for the author's words.

import 'package:deskilo_task_recording/task_guide.dart';
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/action_registry.dart' show uiRoutes;
import '../../guide/guide_destination.dart';
import '../guide_host/guide_step_text.dart'
    show guideDestinationLabel, guideStepText;
import '../recorder_labels.dart';

/// What the author can do to one step. Null means: not for this step.
typedef GuideStepEdits = ({
  VoidCallback onText,
  VoidCallback? onUp,
  VoidCallback? onDown,
  VoidCallback onNote,
  VoidCallback? onJoin,
  VoidCallback? onDelete,
  VoidCallback? onOpen,
  ValueChanged<bool> onOptional,
  ValueChanged<String> onDestination,
  VoidCallback? onAdviceAdd,
  ValueChanged<GuideStep> onAdviceEdit,
  ValueChanged<GuideStep> onAdviceDelete,
});

/// A step as the reader will see it, its controls, and for a command the
/// advice after a refusal.
class GuideStepCard extends StatelessWidget {
  const GuideStepCard({
    super.key,
    required this.step,
    required this.destination,
    required this.edits,
  });

  final GuideStep step;

  /// The page the step is on; null when it names none.
  final String? destination;
  final GuideStepEdits edits;

  /// One icon button, 48 px, named by [tooltip].
  Widget _button(String key, String tooltip, IconData icon, VoidCallback? on) =>
      IconButton(
        key: ValueKey('guide-$key'),
        tooltip: tooltip,
        icon: Icon(icon),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        onPressed: on,
      );

  /// Order, words, note, join and delete, wrapped where the page is narrow.
  Widget _controls(BuildContext context) {
    final l10n = context.l10n;
    final id = step.id;
    return Wrap(
      children: [
        _button('up-$id', l10n.guideEditMoveUp, Icons.arrow_upward, edits.onUp),
        _button('down-$id', l10n.guideEditMoveDown, Icons.arrow_downward, edits.onDown),
        _button('edit-$id', l10n.taskGuideEditText, Icons.edit_outlined, edits.onText),
        _button('note-$id', l10n.guideEditAddNote, Icons.note_add_outlined, edits.onNote),
        _button('join-$id', l10n.guideEditJoin, Icons.merge_type, edits.onJoin),
        _button('delete-$id', l10n.guideEditDelete, Icons.delete_outline, edits.onDelete),
      ],
    );
  }

  /// The advice after a refusal: each line with its words and its buttons.
  List<Widget> _advice(BuildContext context) {
    final l10n = context.l10n;
    return [
      const SizedBox(height: AppSpacing.sm),
      Text(l10n.guideAdviceTitle, style: Theme.of(context).textTheme.titleSmall),
      for (final advice in step.recovery)
        Row(
          children: [
            Expanded(child: Text(guideStepText(l10n, advice))),
            _button('advice-edit-${advice.id}', l10n.guideAdviceEdit,
                Icons.edit_outlined, () => edits.onAdviceEdit(advice)),
            _button('advice-delete-${advice.id}', l10n.guideAdviceDelete,
                Icons.delete_outline, () => edits.onAdviceDelete(advice)),
          ],
        ),
      TextButton.icon(
        key: ValueKey('guide-advice-add-${step.id}'),
        onPressed: edits.onAdviceAdd,
        icon: const Icon(Icons.add),
        label: Text(l10n.guideAdviceAdd),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final onOpen = edits.onOpen;
    return Card(
      key: ValueKey('guide-step-${step.id}'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              guideStepText(l10n, step),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            _controls(context),
            const SizedBox(height: AppSpacing.sm),
            AppDropdownField<String>(
              key: ValueKey('guide-destination-${step.id}-$destination'),
              value: destination,
              label: l10n.guideHostDestination,
              helper: destination == null
                  ? (l10n.guideHostDestinationMissing)
                  : null,
              items: [
                for (final page in ({
                  ...uiRoutes.where(isGuideDestination),
                  ...guideMeDestinations,
                }.toList()..sort()))
                  (page, guideDestinationLabel(l10n, page)),
              ],
              onChanged: (value) {
                if (value != null) edits.onDestination(value);
              },
            ),
            if (onOpen != null)
              TextButton.icon(
                key: ValueKey('guide-preview-${step.id}'),
                onPressed: onOpen,
                icon: const Icon(Icons.open_in_new),
                label: Text(l10n.guideHostShowMe),
              ),
            if (step.isCommand)
              Text(
                l10n.taskGuideWaitsFor(
                  step.expectedOutcomes
                      .map((o) => outcomeLabel(l10n, o) ?? o)
                      .join(' / '),
                ),
              ),
            if (step.isCommand) ..._advice(context),
            AppSwitchRow(
              key: ValueKey('guide-optional-${step.id}'),
              title: l10n.taskGuideOptional,
              value: step.optional,
              onChanged: edits.onOptional,
            ),
          ],
        ),
      ),
    );
  }
}

/// Asks for the author's words, starting from [initial]. Answers the text, or
/// null when the person changed their mind.
class GuideTextDialog extends StatefulWidget {
  const GuideTextDialog({super.key, required this.initial, this.title});

  final String initial;

  /// What the words are for; "Write the words" when null.
  final String? title;

  @override
  State<GuideTextDialog> createState() => _GuideTextDialogState();
}

class _GuideTextDialogState extends State<GuideTextDialog> {
  late final _text = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return TaskChoice(
      title: widget.title ?? l10n.taskGuideEditText,
      content: AppTextField(
        key: const ValueKey('guide-text-field'),
        controller: _text,
        label: l10n.taskGuideTextLabel,
        autofocus: true,
        maxLines: 4,
        maxLength: const GuideLimits().maxTextLength,
      ),
      actions: [
        TextButton(
          key: const ValueKey('guide-draft-text-button'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('guide-draft-filled-button'),
          onPressed: () => Navigator.of(context).pop(_text.text),
          child: Text(material.okButtonLabel),
        ),
      ],
    );
  }
}
