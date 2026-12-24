// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3608 B1 -- the choice controls of a form, as the kit has them: a switch row and a row of choice chips. A raw `Switch` or
// `ChoiceChip` in a task's body changes a value without the task knowing it was changed (a swipe or a back press would then
// drop the change unasked); these two tell the task, so a form uses them instead.
import 'package:flutter/material.dart';

import '../theme/app_spacing.dart';
import 'adaptive/task_surface.dart';
import 'form_kit.dart' show FormErrorsScope;

/// One choice of [AppChoiceChips]: the value it stands for, its words, the key a test finds it by and whether it can be
/// chosen now.
class AppChoice<T> {
  const AppChoice({required this.value, required this.label, required this.key, this.enabled = true, this.icon});

  final T value;
  final String label;
  final Key key;
  final bool enabled;

  /// #4795 -- in [AppSegmentedChoice], the symbol shown instead of the words; the words are then its tooltip and its
  /// name for a screen reader.
  final IconData? icon;
}

/// #4795 -- one of a few choices side by side as segments (a direction, a kind): the chosen one is selected; a tap names
/// the choice and tells the task it changed.
class AppSegmentedChoice<T> extends StatelessWidget {
  const AppSegmentedChoice({super.key, required this.choices, required this.selected, required this.onSelected});

  final List<AppChoice<T>> choices;
  final T selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    segments: [
      for (final c in choices)
        ButtonSegment<T>(
          value: c.value,
          enabled: c.enabled,
          icon: c.icon == null ? null : Icon(c.icon, key: c.key),
          label: c.icon == null ? Text(c.label, key: c.key) : null,
          tooltip: c.icon == null ? null : c.label,
        ),
    ],
    selected: {selected},
    onSelectionChanged: (chosen) {
      TaskSession.maybeOf(context)?.markChanged();
      onSelected(chosen.first);
    },
  );
}

/// A row of single-choice chips: the chosen one is selected; a tap names the choice and tells the task it changed.
class AppChoiceChips<T> extends StatelessWidget {
  const AppChoiceChips({super.key, required this.choices, required this.selected, required this.onSelected});

  final List<AppChoice<T>> choices;
  final T? selected;
  final ValueChanged<T> onSelected;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    children: [
      for (final c in choices)
        ChoiceChip(
          key: c.key,
          label: Text(c.label),
          selected: selected == c.value,
          onSelected: !c.enabled ? null : (_) {
            TaskSession.maybeOf(context)?.markChanged();
            onSelected(c.value);
          },
        ),
    ],
  );
}

/// One row of [AppRadioRows]: the value it stands for, the key a test finds it by, its words as widgets, and what belongs
/// to it and stands under it while it is drawn.
class AppRadioRow<T> {
  const AppRadioRow({required this.value, required this.key, required this.title, this.subtitle, this.below});

  final T value;
  final Key key;
  final Widget title;
  final Widget? subtitle;
  final Widget? below;
}

/// One choice among rows that need more words than a chip holds; one is always set, and a tap tells the task it changed.
class AppRadioRows<T> extends StatelessWidget {
  const AppRadioRows({super.key, required this.rows, required this.selected, required this.onSelected});

  final List<AppRadioRow<T>> rows;
  final T selected;

  /// Null while nothing can be chosen.
  final ValueChanged<T>? onSelected;

  @override
  Widget build(BuildContext context) => RadioGroup<T>(
    groupValue: selected,
    onChanged: (value) {
      if (value == null || onSelected == null) return;
      TaskSession.maybeOf(context)?.markChanged();
      onSelected!(value);
    },
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows) ...[
          RadioListTile<T>(
            key: row.key,
            contentPadding: EdgeInsets.zero,
            value: row.value,
            title: row.title,
            subtitle: row.subtitle,
          ),
          ?row.below,
        ],
      ],
    ),
  );
}

/// #4372 -- a row of many-choice chips: each chosen one is selected; a tap names the choice and tells the task it changed.
class AppFilterChips<T> extends StatelessWidget {
  const AppFilterChips({super.key, required this.choices, required this.selected, required this.onToggled});

  final List<AppChoice<T>> choices;
  final Set<T> selected;
  final ValueChanged<T> onToggled;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 4,
    children: [
      for (final c in choices)
        FilterChip(
          key: c.key,
          label: Text(c.label),
          selected: selected.contains(c.value),
          onSelected: !c.enabled ? null : (_) {
            TaskSession.maybeOf(context)?.markChanged();
            onToggled(c.value);
          },
        ),
    ],
  );
}

/// A row with a title and a switch: a change names the new value and tells the task it changed.
class AppSwitchRow extends StatelessWidget {
  const AppSwitchRow({super.key, required this.title, required this.value, required this.onChanged, this.subtitle});

  final String title;

  /// #4795 -- a line under the title saying what the switch decides.
  final String? subtitle;
  final bool value;

  /// Null shows the switch disabled (for example while the form saves).
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: value,
      onChanged: change == null
          ? null
          : (v) {
              TaskSession.maybeOf(context)?.markChanged();
              change(v);
            },
    );
  }
}

/// #4795 -- a box ticked or not inside a form: a change names the new value and tells the task it changed. With a
/// [title] it is a row whose whole line toggles, the box first; without one it is the box alone, for a line that says
/// what it is beside it, and [semanticLabel] names it. [onChanged] null shows it disabled.
class AppCheckbox extends StatelessWidget {
  const AppCheckbox({super.key, required this.value, required this.onChanged, this.title, this.semanticLabel});

  /// Ticked or not; null shows the box mixed (some of several hold it), and a change then names false.
  final bool? value;
  final ValueChanged<bool>? onChanged;
  final String? title;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final change = onChanged;
    final tick = change == null
        ? null
        : (bool? v) {
            TaskSession.maybeOf(context)?.markChanged();
            change(v ?? false);
          };
    if (title case final title?) {
      return CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        tristate: value == null,
        value: value,
        title: Text(title),
        onChanged: tick,
      );
    }
    return Semantics(
      label: semanticLabel,
      child: Checkbox(tristate: value == null, value: value, onChanged: tick),
    );
  }
}

/// #4794 -- the problem of a field that is not a text field (a group of chips, a span of hours), under it as a text
/// field's error stands under the field: in the error colour, at the size of a field's helper, and said when it
/// appears. [text] is the problem itself; without one, the form's problem under [fieldKey] (none: nothing is drawn).
class FieldProblem extends StatelessWidget {
  const FieldProblem({super.key, this.text, this.fieldKey})
    : assert(text != null || fieldKey != null, 'a problem, or the field whose problem it shows');

  final String? text;
  final String? fieldKey;

  @override
  Widget build(BuildContext context) {
    final problem = text ?? FormErrorsScope.maybeOf(context)?.errors[fieldKey];
    if (problem == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(top: AppSpacing.xs),
        child: Text(problem, style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.error)),
      ),
    );
  }
}
