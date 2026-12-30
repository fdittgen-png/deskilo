// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one dialog a member's booking cap is picked in: presets, a reset and, where the cap takes any number, a field.
import 'package:flutter/material.dart';

import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import 'member_limit_rules.dart';

/// The field for a number that is no preset: its [label], what [read] makes of the text (null for a number that cannot
/// be used) and the [problem] told then.
typedef MemberLimitField = ({String label, int? Function(String text) read, String problem});

/// What one cap shows: its words, its choices and the value it has now, null for none of its own.
class MemberLimitChoice {
  const MemberLimitChoice({
    required this.title,
    required this.explanation,
    required this.helpAnchor,
    required this.resetLabel,
    required this.presets,
    required this.current,
    required this.resetKey,
    required this.presetKey,
    required this.cancelKey,
    this.field,
  });

  final String title;
  final String explanation;

  /// The help the dot opens; it stands at the field, or at the explanation where there is none.
  final String helpAnchor;
  final String resetLabel;
  final List<int> presets;
  final int? current;
  final Key resetKey;

  /// The key of a preset, a literal pattern at the call so that the task recorder names it.
  final Key Function(int preset) presetKey;
  final Key cancelKey;
  final MemberLimitField? field;
}

/// Asks for a cap of [choice]; closing the dialog without a choice is a [LimitCancelled].
Future<MemberLimitPick> pickMemberLimit(BuildContext context, MemberLimitChoice choice) async =>
    await showAppDialog<MemberLimitPick>(context: context, builder: (_) => _MemberLimitDialog(choice)) ??
    const LimitCancelled();

/// The dialog of one cap; it holds the text of its field and the problem of the last try.
class _MemberLimitDialog extends StatefulWidget {
  const _MemberLimitDialog(this.choice);

  final MemberLimitChoice choice;

  @override
  State<_MemberLimitDialog> createState() => _MemberLimitDialogState();
}

class _MemberLimitDialogState extends State<_MemberLimitDialog> {
  final _typed = TextEditingController();
  String? _problem;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  /// Closes the dialog with [pick].
  void _answer(MemberLimitPick pick) => Navigator.of(context).pop(pick);

  /// Answers with the typed number, or says at the field why it cannot be used and stays open.
  void _save(MemberLimitField field) {
    final value = field.read(_typed.text);
    if (value != null) return _answer(LimitNumber(value));
    setState(() => _problem = field.problem);
  }

  /// The reset and the presets, the current one marked.
  Widget _choices(MemberLimitChoice choice) => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.xs,
    children: [
      ChoiceChip(
        key: choice.resetKey,
        label: Text(choice.resetLabel),
        selected: choice.current == null,
        onSelected: (_) => _answer(const LimitReset()),
      ),
      for (final preset in choice.presets)
        ChoiceChip(
          key: choice.presetKey(preset),
          label: Text('$preset'),
          selected: choice.current == preset,
          onSelected: (_) => _answer(LimitNumber(preset)),
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final choice = widget.choice;
    final field = choice.field;
    final help = HelpDot(l10n.helpHintMembersTopic, anchor: choice.helpAnchor);
    return AlertDialog(
      scrollable: true,
      title: Text(choice.title),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(choice.explanation, style: Theme.of(context).textTheme.bodySmall)),
              if (field == null) help,
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          _choices(choice),
          if (field != null) ...[
            const SizedBox(height: AppSpacing.md),
            AppTextField(
              key: const ValueKey('member-admin-actions-limit-field'),
              controller: _typed,
              keyboardType: TextInputType.number,
              label: field.label,
              error: _problem,
              onChanged: (_) => setState(() => _problem = null),
              onSubmitted: (_) => _save(field),
              help: help,
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: choice.cancelKey,
          onPressed: () => _answer(const LimitCancelled()),
          child: Text(l10n.commonCancel),
        ),
        if (field != null)
          FilledButton(
            key: const ValueKey('member-admin-actions-save'),
            onPressed: () => _save(field),
            child: Text(l10n.commonSave),
          ),
      ],
    );
  }
}
