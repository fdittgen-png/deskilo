// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a board is narrowed by. The choices open as a short task, and each is applied at once so that the board behind
// follows; under the tools stands what was chosen, taken off with one tap. Where nothing is chosen the board has that room.
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../l10n/context_l10n.dart';
import '../../theme/app_spacing.dart';
import '../adaptive/task_choice.dart';
import '../adaptive/task_surface.dart';
import '../dropdown_field.dart';
import '../edge_fade_scroll.dart';
import '../form_kit.dart';

/// One thing a board is narrowed by: its [name] in keys, what it keeps, and the filter [without] it.
typedef BoardFilterInUse<F> = ({String name, String words, F without});

/// The choices of a filter, drawn for the one in use.
typedef BoardFilterFields<F> = Widget Function(BuildContext context, F filter, ValueChanged<F> onChanged);

/// One choice of a filter: its [name] in keys, what people call it, its [values] by their words, the one [chosen], and the
/// filter once another is chosen, or none.
@immutable
class BoardFilterChoice<F> {
  const BoardFilterChoice(this.name, this.label, this.values, {required this.chosen, required this.choose});

  final String name;
  final String label;
  final Map<String, String> values;
  final String? chosen;
  final F Function(String? value) choose;
}

/// What is chosen among [choices], for the line under the tools.
List<BoardFilterInUse<F>> choicesInUse<F>(AppLocalizations l10n, List<BoardFilterChoice<F>> choices) => [
  for (final choice in choices)
    if (choice.chosen case final chosen?)
      (
        name: choice.name,
        words: l10n.calendarDeskFilterChip(choice.label, choice.values[chosen] ?? ''),
        without: choice.choose(null),
      ),
];

/// The choices of a filter under one another, each a field that offers "All" first.
BoardFilterFields<F> choiceFields<F>(List<BoardFilterChoice<F>> Function(F filter) choicesOf) =>
    (context, filter, onChanged) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, choice) in choicesOf(filter).indexed) ...[
          if (index > 0) const FormGap(),
          AppDropdownField<String?>(
            key: ValueKey('board-choice-${choice.name}'),
            label: choice.label,
            value: choice.chosen,
            items: [
              (null, context.l10n.calendarDeskAll),
              for (final MapEntry(:key, :value) in choice.values.entries) (key, value),
            ],
            onChanged: (value) => onChanged(choice.choose(value)),
          ),
        ],
      ],
    );

/// Opens the choices of [filter].
Future<void> openBoardFilters<F>(
  BuildContext context, {
  required F filter,
  required BoardFilterFields<F> fields,
  required ValueChanged<F> onChanged,
}) => showTask<void>(
  context,
  size: TaskSize.short,
  builder: (_) => _FilterTask<F>(filter: filter, fields: fields, onChanged: onChanged),
);

class _FilterTask<F> extends StatefulWidget {
  const _FilterTask({required this.filter, required this.fields, required this.onChanged});

  final F filter;
  final BoardFilterFields<F> fields;
  final ValueChanged<F> onChanged;

  @override
  State<_FilterTask<F>> createState() => _FilterTaskState<F>();
}

class _FilterTaskState<F> extends State<_FilterTask<F>> {
  late F _filter = widget.filter;

  @override
  Widget build(BuildContext context) => TaskChoice(
    title: context.l10n.calendarFilters,
    content: widget.fields(context, _filter, (next) {
      setState(() => _filter = next);
      widget.onChanged(next);
    }),
    actions: [
      FilledButton(
        key: const ValueKey('board-filters-close'),
        onPressed: () => Navigator.of(context).pop(),
        child: Text(context.l10n.commonClose),
      ),
    ],
  );
}

/// What is chosen, on one line that scrolls sideways.
class BoardFilterLine<F> extends StatelessWidget {
  const BoardFilterLine({required this.inUse, required this.onChanged, super.key});

  final List<BoardFilterInUse<F>> inUse;
  final ValueChanged<F> onChanged;

  @override
  Widget build(BuildContext context) => inUse.isEmpty
      ? const SizedBox.shrink()
      : EdgeFadeScroll(
          child: Padding(
            padding: AppSpacing.smH,
            child: Row(
              spacing: AppSpacing.sm,
              children: [
                for (final (:name, :words, :without) in inUse)
                  InputChip(
                    key: ValueKey('board-filter-$name'),
                    label: Text(words),
                    onDeleted: () => onChanged(without),
                  ),
              ],
            ),
          ),
        );
}
