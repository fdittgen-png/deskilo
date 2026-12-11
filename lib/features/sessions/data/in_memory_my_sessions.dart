// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- the person's own sessions answered in memory, as `my_sessions_page_v1` answers them (the Demo's): the rows
// of the businesses a source names, in the window asked, one page, each business's own zone.
import '../../../core/data/host_composition.dart';
import '../../../core/data/host_read.dart';
import '../domain/my_sessions.dart';

class InMemoryMySessions implements MySessionsRepository {
  const InMemoryMySessions({required this.items, required this.zoneOf});

  /// The persona's bookings of every Demo business that holds classes, read at each page.
  final List<MySessionItem> Function() items;

  /// The zone of a Demo business, as its workspace row holds it.
  final String? Function(String workspaceId) zoneOf;

  @override
  Future<MySessionsPage> page(HostSource source, HostQuery query) async {
    final ascending = query.direction == HostDirection.ascending;
    final rows = [
      for (final i in items())
        if (source.workspaceIds.contains(i.workspaceId) &&
            (query.workspaceId == null || query.workspaceId == i.workspaceId) &&
            i.startsAt.isBefore(query.to) &&
            i.endsAt.isAfter(query.from))
          i,
    ]..sort((a, b) {
        final byStart = ascending ? a.startsAt.compareTo(b.startsAt) : b.startsAt.compareTo(a.startsAt);
        return byStart != 0 ? byStart : (ascending ? a.id.compareTo(b.id) : b.id.compareTo(a.id));
      });
    return MySessionsPage(
      items: List.unmodifiable(rows),
      next: null,
      hasMore: false,
      zones: {
        for (final id in {for (final r in rows) r.workspaceId})
          id: ?zoneOf(id),
      },
    );
  }
}
