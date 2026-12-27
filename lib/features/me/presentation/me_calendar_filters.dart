// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the person's calendar is narrowed by, on one line that scrolls sideways: the businesses, each in its hue, the
// groups of dates and the projects.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/calendar/calendar_group_style.dart';
import '../../../core/ui/me_kit/me_narrow.dart';
import '../../../core/ui/me_kit/me_source_chip.dart';
import 'me_calendar_style.dart';

class MeCalendarFilters extends StatelessWidget {
  const MeCalendarFilters({
    required this.businesses,
    required this.tests,
    required this.offered,
    required this.business,
    required this.kinds,
    required this.onBusiness,
    required this.onKinds,
    super.key,
  });

  /// The names of the businesses by their ids.
  final Map<String, String> businesses;

  /// Which of them hold test data.
  final Set<String> tests;
  final List<MeCalendarFilter> offered;

  /// What is chosen; null for all.
  final String? business;
  final MeCalendarFilter? kinds;
  final ValueChanged<String?> onBusiness;
  final ValueChanged<MeCalendarFilter?> onKinds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, scheme = Theme.of(context).colorScheme;
    return MeBusinessLine(
      key: const ValueKey('me-calendar-filters'),
      keys: 'me-calendar-business',
      businesses: businesses,
      tests: tests,
      chosen: business,
      onChosen: onBusiness,
      more: [
        for (final filter in offered)
          Tooltip(
            message: filter.help(l10n) ?? '',
            child: MeSourceChip(
              chipKey: ValueKey('me-calendar-group-${filter.name}'),
              label: filter.label(l10n),
              icon: filter.icon,
              iconColor: calendarGroupColor(scheme, filter.group),
              selected: kinds == filter,
              onSelected: () => onKinds(kinds == filter ? null : filter),
            ),
          ),
      ],
    );
  }
}
