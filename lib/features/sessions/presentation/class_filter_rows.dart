// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the filters of a list of classes: the service, the practitioner and the level, each a row of the
// kit's chips that wraps, All first. A filter with fewer than two choices is not offered unless it is chosen, so a studio
// with one teacher shows no teacher filter. The booking page and the class directory share it.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/filter_chips.dart';
import '../domain/class_filter.dart';

export '../domain/class_filter.dart';

/// The choices of each filter, read from the classes on hand.
typedef ClassFilterChoices = ({
  List<ClassFilterChoice> services,
  List<ClassFilterChoice> practitioners,
  List<ClassFilterChoice> levels,
});

class ClassFilterRows extends StatelessWidget {
  const ClassFilterRows({super.key, required this.choices, required this.filter, required this.onChanged});

  final ClassFilterChoices choices;
  final ClassFilter filter;
  final ValueChanged<ClassFilter> onChanged;

  /// Whether the rows show anything for [choices] and [filter].
  static bool offers(ClassFilterChoices choices, ClassFilter filter) =>
      filter.active || choices.services.length > 1 || choices.practitioners.length > 1 || choices.levels.length > 1;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (!offers(choices, filter)) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('class-filters'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ..._row(context, 'service', l.sessionBookingColumnClass, choices.services, filter.service,
            (v) => onChanged(filter.withService(v))),
        ..._row(context, 'practitioner', l.sessionTimetablePractitioner, choices.practitioners, filter.practitioner,
            (v) => onChanged(filter.withPractitioner(v))),
        ..._row(context, 'level', l.servicesLevel, choices.levels, filter.level, (v) => onChanged(filter.withLevel(v))),
      ],
    );
  }

  /// One filter: its name, then All and each of its [options]; '' stands for All.
  List<Widget> _row(
    BuildContext context,
    String id,
    String label,
    List<ClassFilterChoice> options,
    String? chosen,
    ValueChanged<String?> onChosen,
  ) {
    if (options.length < 2 && chosen == null) return const [];
    return [
      Padding(
        padding: const EdgeInsets.only(top: AppSpacing.sm, bottom: AppSpacing.xs),
        child: Text(label, style: Theme.of(context).textTheme.labelLarge),
      ),
      // one semantics node per filter: its chips are read as one group, never merged into the classes around them
      Semantics(container: true, child: FilterChips<String>(
        key: ValueKey('class-filter-$id'),
        selected: chosen ?? '',
        onSelected: (v) => onChosen(v.isEmpty ? null : v),
        options: [
          (value: '', label: context.l10n.calendarDeskAll, key: ValueKey('class-filter-$id-all')),
          for (final o in options) (value: o.key, label: o.label, key: ValueKey('class-filter-$id-${o.key}')),
        ],
      )),
    ];
  }
}
