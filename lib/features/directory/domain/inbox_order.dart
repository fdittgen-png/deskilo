// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which conversations the inbox shows and under which heading each stands: the pinned ones, then one line of time, the
// newest first. No widget, no provider.
import '../../../core/text/collation.dart';
import 'messenger.dart';

/// The inbox's exclusive views: every conversation, the unread ones, the archived ones.
enum InboxView { all, unread, archived }

/// Where a conversation takes place that is of no business: between people.
const String betweenPeople = '';

/// Where [entry] takes place: the id of its business, or [betweenPeople].
String inboxPlaceOf(InboxEntry entry) => entry.workspaceId ?? betweenPeople;

/// What the inbox is narrowed by; a null [place] is every place.
typedef InboxNarrowing = ({InboxView view, String? place, String words});

/// What a person marked a conversation with, on its server or on this device.
typedef InboxMarked = ({bool Function(InboxEntry entry) pinned, bool Function(InboxEntry entry) archived});

/// The businesses the conversations of [entries] take place in, by id, in the order of their names.
Map<String, String> inboxBusinesses(Iterable<InboxEntry> entries) {
  final names = {
    for (final entry in entries)
      if (entry.workspaceId case final id? when entry.workspaceName.isNotEmpty) id: entry.workspaceName,
  };
  return {
    for (final MapEntry(:key, :value) in names.entries.toList()..sort((a, b) => compareNames(a.value, b.value)))
      key: value,
  };
}

/// The conversations of [entries] that [by] leaves, in their order.
List<InboxEntry> inboxShown(Iterable<InboxEntry> entries, InboxNarrowing by, InboxMarked marks) {
  final words = foldForSearch(by.words.trim());
  bool says(InboxEntry entry) =>
      words.isEmpty || [entry.title, entry.lastBody, entry.workspaceName].any((text) => foldForSearch(text).contains(words));
  return [
    for (final entry in entries)
      if (marks.archived(entry) == (by.view == InboxView.archived) &&
          (by.view != InboxView.unread || entry.unread > 0) &&
          (by.place == null || inboxPlaceOf(entry) == by.place) &&
          says(entry))
        entry,
  ];
}

/// The headings of the inbox, in their order.
enum InboxHeading { pinned, today, yesterday, earlier }

/// [entries], the newest first, each heading with the conversations that stand under it; one with none is left out.
/// [daysAgo] counts on the person's own clock.
Map<InboxHeading, List<InboxEntry>> inboxByHeading(
  Iterable<InboxEntry> entries, {
  required bool Function(InboxEntry entry) pinned,
  required int Function(DateTime at) daysAgo,
}) {
  final under = {for (final heading in InboxHeading.values) heading: <InboxEntry>[]};
  for (final entry in entries) {
    final heading = pinned(entry)
        ? InboxHeading.pinned
        : switch (daysAgo(entry.lastAt)) {
            <= 0 => InboxHeading.today,
            1 => InboxHeading.yesterday,
            _ => InboxHeading.earlier,
          };
    under[heading]!.add(entry);
  }
  return under..removeWhere((_, entries) => entries.isEmpty);
}
