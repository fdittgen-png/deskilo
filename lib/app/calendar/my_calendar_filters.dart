// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person's calendar is narrowed by: the kinds of entries, and whose they are for who may look at another member's.
import 'package:flutter/material.dart';

import '../../core/calendar/calendar_item.dart';
import '../../core/calendar/calendar_kind_labels.dart';
import '../../core/l10n/customer_name_text.dart';
import '../../core/text/collation.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/board/board_filters.dart';
import '../../core/ui/dropdown_field.dart';
import '../../core/ui/form_kit.dart';
import '../../l10n/app_localizations.dart';

@immutable
class MyCalendarFilter {
  const MyCalendarFilter({this.memberId, this.kinds});

  /// Whose entries; null for the person's own.
  final String? memberId;

  /// The kinds shown; null for all of them.
  final Set<CalendarKind>? kinds;

  /// With [kind] among those shown, or not; none left is all.
  MyCalendarFilter withKind(CalendarKind kind, {required bool shown}) {
    final next = shown ? {...?kinds, kind} : ({...?kinds}..remove(kind));
    return MyCalendarFilter(memberId: memberId, kinds: next.isEmpty ? null : next);
  }
}

class MyCalendarFilters {
  const MyCalendarFilters(this.l10n, {required this.offered, required this.members, required this.names});

  final AppLocalizations l10n;

  /// The kinds this business has.
  final List<CalendarKind> offered;

  /// The other members whose calendar the person may open, by id; none for who sees their own only.
  final Map<String, String> members;

  /// Everybody's name by id: a link may name the person themselves.
  final Map<String, String> names;

  List<BoardFilterInUse<MyCalendarFilter>> inUse(MyCalendarFilter filter) => [
    if (filter.memberId case final id?)
      (name: 'member', words: customerNameText(l10n, names[id]), without: MyCalendarFilter(kinds: filter.kinds)),
    for (final kind in filter.kinds ?? const <CalendarKind>{})
      (name: kind.wire, words: calendarKindLabel(l10n, kind), without: filter.withKind(kind, shown: false)),
  ];

  Widget fields(BuildContext context, MyCalendarFilter filter, ValueChanged<MyCalendarFilter> onChanged) {
    final byName = members.entries.toList()..sort((a, b) => compareNames(a.value, b.value));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (byName.isNotEmpty) ...[
          AppDropdownField<String?>(
            key: const ValueKey('my-calendar-whose'),
            label: l10n.calendarDeskColumnMember,
            value: members.containsKey(filter.memberId) ? filter.memberId : null,
            items: [
              (null, l10n.calendarMemberMe),
              for (final MapEntry(:key, :value) in byName) (key, customerNameText(l10n, value)),
            ],
            onChanged: (id) => onChanged(MyCalendarFilter(memberId: id, kinds: filter.kinds)),
          ),
          const FormGap(),
        ],
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            FilterChip(
              key: const ValueKey('calendar-kind-all'),
              label: Text(l10n.eventsFilterAll),
              selected: filter.kinds == null,
              onSelected: (_) => onChanged(MyCalendarFilter(memberId: filter.memberId)),
            ),
            for (final kind in offered)
              FilterChip(
                key: ValueKey('calendar-kind-${kind.wire}'),
                // the chip's own tick would cover its icon
                showCheckmark: false,
                avatar: Icon(calendarKindIcon(kind), size: 18),
                label: Text(calendarKindLabel(l10n, kind)),
                selected: filter.kinds?.contains(kind) ?? false,
                onSelected: (shown) => onChanged(filter.withKind(kind, shown: shown)),
              ),
          ],
        ),
      ],
    );
  }
}
