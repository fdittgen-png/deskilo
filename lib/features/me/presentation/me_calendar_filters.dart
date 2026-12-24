// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the person's calendar is narrowed by, on one line that scrolls sideways: the businesses, each in its hue, the
// groups of dates and the projects.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/calendar/calendar_group_style.dart';
import '../../../core/ui/edge_fade_scroll.dart';
import 'kit/me_source_chip.dart';
import 'kit/me_tokens.dart';
import 'me_calendar_style.dart';

class MeCalendarFilters extends StatelessWidget {
  const MeCalendarFilters({
    required this.businesses,
    required this.offered,
    required this.business,
    required this.kinds,
    required this.onBusiness,
    required this.onKinds,
    super.key,
  });

  /// The names of the businesses by their ids.
  final Map<String, String> businesses;
  final List<MeCalendarFilter> offered;

  /// What is chosen; null for all.
  final String? business;
  final MeCalendarFilter? kinds;
  final ValueChanged<String?> onBusiness;
  final ValueChanged<MeCalendarFilter?> onKinds;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, tokens = MeTokens.of(context), scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: l10n.meCalendarBusinessFilter,
      container: true,
      child: EdgeFadeScroll(
        key: const ValueKey('me-calendar-filters'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.s1),
          child: Row(
            spacing: MeSpace.s2,
            children: [
              MeSourceChip(
                chipKey: const ValueKey('me-calendar-business-all'),
                label: l10n.meCalendarAllBusinesses,
                icon: Icons.layers_outlined,
                selected: business == null,
                onSelected: () => onBusiness(null),
              ),
              for (final MapEntry(key: id, value: name) in businesses.entries)
                MeSourceChip(
                  chipKey: ValueKey('me-calendar-business-$id'),
                  label: name,
                  hue: tokens.sourceHueOf(id),
                  selected: business == id,
                  onSelected: () => onBusiness(id),
                ),
              const SizedBox(height: MeLayout.minTarget, child: VerticalDivider(width: 1)),
              for (final filter in offered)
                FilterChip(
                  key: ValueKey('me-calendar-group-${filter.name}'),
                  showCheckmark: false,
                  avatar: Icon(filter.icon, size: MeSpace.s4, color: calendarGroupColor(scheme, filter.group)),
                  label: Text(filter.label(l10n)),
                  selected: kinds == filter,
                  onSelected: (on) => onKinds(on ? filter : null),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
