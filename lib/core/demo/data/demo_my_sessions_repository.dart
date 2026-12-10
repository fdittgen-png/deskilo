// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- the visitor's own sessions as `my_sessions_page_v1` answers them on the Demo's one installation: the
// bookings of the persona in each Demo business that holds classes, in the window asked, one page, each business's own
// zone. A business the source does not name is not read.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../data/host_composition.dart';
import '../../data/host_read.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import 'demo_sessions.dart' show MySessionItem, MySessionsPage, MySessionsRepository, demoMySessions, mySessionsRepositoryProvider;

class DemoMySessionsRepository implements MySessionsRepository {
  const DemoMySessionsRepository({required this.items, required this.zoneOf});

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

/// #3634 -- Me's sessions in the Demo: the persona's bookings of the reference business's classes ([demoFirstSpaceId],
/// whose money keeps them), named and zoned as its workspace row says.
Override demoMySessionsOverride(DemoFixture fixture) {
  final rows = fixture.workspaces.workspaces;
  return mySessionsRepositoryProvider.overrideWithValue(
    DemoMySessionsRepository(
      items: () => demoMySessions(
        fixture.money,
        fixture.actor.memberId,
        workspaceId: demoFirstSpaceId,
        workspaceName: rows.where((w) => w.id == demoFirstSpaceId).firstOrNull?.name ?? demoFirstSpaceId,
      ),
      zoneOf: (id) => rows.where((w) => w.id == id).firstOrNull?.timezone,
    ),
  );
}
