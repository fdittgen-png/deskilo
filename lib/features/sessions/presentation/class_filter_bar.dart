// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the filters of a list of classes, as one row of chips that wraps: the service, the practitioner and
// the level. Each chip opens its choices (All first); a filter with fewer than two choices is not offered unless it is
// chosen, so a studio with one teacher shows no teacher filter. The booking page and the class directory share it.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/class_filter.dart';

export '../domain/class_filter.dart';

/// The choices of each filter, read from the classes on hand.
typedef ClassFilterChoices = ({
  List<ClassFilterChoice> services,
  List<ClassFilterChoice> practitioners,
  List<ClassFilterChoice> levels,
});

class ClassFilterBar extends StatelessWidget {
  const ClassFilterBar({super.key, required this.choices, required this.filter, required this.onChanged});

  final ClassFilterChoices choices;
  final ClassFilter filter;
  final ValueChanged<ClassFilter> onChanged;

  /// Whether the bar shows anything for [choices] and [filter].
  static bool offers(ClassFilterChoices choices, ClassFilter filter) =>
      filter.active || choices.services.length > 1 || choices.practitioners.length > 1 || choices.levels.length > 1;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    if (!offers(choices, filter)) return const SizedBox.shrink();
    return Wrap(
      key: const ValueKey('class-filters'),
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        _FilterMenu(
          id: 'service',
          label: l.sessionBookingColumnClass,
          choices: choices.services,
          chosen: filter.service,
          onChosen: (v) => onChanged(filter.withService(v)),
        ),
        _FilterMenu(
          id: 'practitioner',
          label: l.sessionTimetablePractitioner,
          choices: choices.practitioners,
          chosen: filter.practitioner,
          onChosen: (v) => onChanged(filter.withPractitioner(v)),
        ),
        _FilterMenu(
          id: 'level',
          label: l.servicesLevel,
          choices: choices.levels,
          chosen: filter.level,
          onChosen: (v) => onChanged(filter.withLevel(v)),
        ),
      ],
    );
  }
}

/// One filter: a chip naming it and what is chosen, opening its choices.
class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    required this.id,
    required this.label,
    required this.choices,
    required this.chosen,
    required this.onChosen,
  });

  /// The empty key stands for All in the menu.
  static const _all = '';

  final String id;
  final String label;
  final List<ClassFilterChoice> choices;
  final String? chosen;
  final ValueChanged<String?> onChosen;

  @override
  Widget build(BuildContext context) {
    if (choices.length < 2 && chosen == null) return const SizedBox.shrink();
    final l = context.l10n;
    final current = choices.where((c) => c.key == chosen).firstOrNull?.label;
    return PopupMenuButton<String>(
      key: ValueKey('class-filter-$id'),
      tooltip: label,
      initialValue: chosen ?? _all,
      onSelected: (key) => onChosen(key == _all ? null : key),
      itemBuilder: (_) => [
        PopupMenuItem(value: _all, key: ValueKey('class-filter-$id-all'), child: Text(l.calendarDeskAll)),
        for (final c in choices)
          PopupMenuItem(value: c.key, key: ValueKey('class-filter-$id-${c.key}'), child: Text(c.label)),
      ],
      child: Chip(
        avatar: Icon(chosen == null ? Icons.filter_list : Icons.filter_alt, size: 18),
        label: Text(current == null ? label : l.classFilterChosen(label, current), overflow: TextOverflow.ellipsis),
        backgroundColor: chosen == null ? null : Theme.of(context).colorScheme.secondaryContainer,
      ),
    );
  }
}
