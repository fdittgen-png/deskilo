// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/text_limits.dart';
import '../../../core/ui/form_kit.dart';

/// Asks for the name of one of my groups; pops the name, trimmed, or null. #4810 -- a blank name, or one another group
/// already has ([taken]), is refused here with its reason, never dropped after the dialog closed.
class GroupNameDialog extends StatefulWidget {
  const GroupNameDialog({
    super.key,
    this.initial = '',
    required this.taken,
  });

  /// The current name when renaming; empty for a new group.
  final String initial;

  /// Whether another group (one of mine, or a fixed one by the name it shows) already has the name.
  final bool Function(String name) taken;

  @override
  State<GroupNameDialog> createState() => _GroupNameDialogState();
}

class _GroupNameDialogState extends State<GroupNameDialog> {
  late final _name = TextEditingController(text: widget.initial);
  String? _problem;

  void _save() {
    final l10n = context.l10n;
    final clean = _name.text.trim();
    final problem = clean.isEmpty
        ? l10n.groupNameNeeded
        : widget.taken(clean)
        ? l10n.groupNameTaken
        : null;
    if (problem != null) return setState(() => _problem = problem);
    Navigator.of(context).pop(clean);
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      title: Text(
        widget.initial.isEmpty ? l10n.groupNewTitle : l10n.groupRenameTitle,
      ),
      content: AppTextField(
        key: const ValueKey('me-group-name-field'),
        controller: _name,
        label: l10n.groupNameLabel,
        autofocus: true,
        maxLength: TextLimits.meGroupName,
        textCapitalization: TextCapitalization.sentences,
        error: _problem,
        onChanged: (_) {
          if (_problem != null) setState(() => _problem = null);
        },
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          key: const ValueKey('me-group-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('me-group-save'),
          onPressed: _save,
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
