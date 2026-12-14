// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving the question on the Web-BI page as a view: its name, who sees it and
// whether a relative period moves with the calendar. It is a form, so it opens
// as a task (a sheet on a phone, a side panel at the desk); the rename is one
// value and stays a dialog (bi_view_dialogs.dart).
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/bi_query.dart';
import '../../domain/bi_saved_view.dart';
import 'bi_toolbar.dart';

/// What the save task answers: the name, who sees the view and the question it keeps.
class BiSaveAnswer {
  const BiSaveAnswer(this.name, this.scope, this.query);

  final String name;
  final BiViewScope scope;
  final BiQueryContext query;
}

/// The body of the save task; pops a [BiSaveAnswer], or nothing when left.
class BiSaveTask extends StatefulWidget {
  const BiSaveTask({
    super.key,
    required this.query,
    required this.today,
    required this.canShare,
    required this.initialName,
  });

  final BiQueryContext query;
  final DateTime today;
  final bool canShare;
  final String initialName;

  @override
  State<BiSaveTask> createState() => _BiSaveTaskState();
}

class _BiSaveTaskState extends State<BiSaveTask> {
  late final _name = TextEditingController(text: widget.initialName);
  var _scope = BiViewScope.private;
  var _fixed = false;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _save(BiPeriod current) {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    Navigator.of(context).pop(
      BiSaveAnswer(
        name,
        _scope,
        _fixed ? widget.query.copyWith(period: BiPeriodRef.fixed(current)) : widget.query,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    final locale = appFormatOf(context).locale;
    final current = widget.query.current(widget.today);
    return TaskChoice(
      title: l10n.biViewSaveAs,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppTextField(
            key: const ValueKey('bi-views-name'),
            controller: _name,
            autofocus: true,
            maxLength: BiSavedView.maxName,
            label: l10n.biViewName,
          ),
          if (widget.canShare)
            AppSegmentedChoice<BiViewScope>(
              key: const ValueKey('bi-views-scope'),
              choices: [
                AppChoice(
                  value: BiViewScope.private,
                  label: l10n.biViewScopePrivate,
                  key: const ValueKey('bi-views-scope-private'),
                ),
                AppChoice(
                  value: BiViewScope.workspace,
                  label: l10n.biViewScopeTeam,
                  key: const ValueKey('bi-views-scope-team'),
                ),
              ],
              selected: _scope,
              onSelected: (scope) => setState(() => _scope = scope),
            ),
          if (widget.query.period.isRelative) ...[
            const SizedBox(height: AppSpacing.sm),
            AppChoiceChips<bool>(
              key: const ValueKey('bi-view-relative-fixed'),
              choices: [
                AppChoice(
                  value: false,
                  label: l10n.biViewPeriodMoves,
                  key: const ValueKey('bi-views-period-moves'),
                ),
                AppChoice(
                  value: true,
                  label: l10n.biViewPeriodFixed(biPeriodLabel(current, l10n, locale)),
                  key: const ValueKey('bi-views-period-fixed'),
                ),
              ],
              selected: _fixed,
              onSelected: (fixed) => setState(() => _fixed = fixed),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('bi-view-share-cancel'),
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(material.cancelButtonLabel),
        ),
        TextButton(
          key: const ValueKey('bi-views-save-ok'),
          onPressed: () => _save(current),
          child: Text(material.saveButtonLabel),
        ),
      ],
    );
  }
}
