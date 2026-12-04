// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3630, #3631 (studio S1, S2) -- the Demo's sessions: its rooms and practitioners, and its timetable, in memory. A service
// is offered as a session when the Demo's own services say so; the timetable's sessions are made from the business's day in
// its zone (the Demo's studio timetable comes with S2's Demo slice).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart'
    show currentWorkspaceProvider;
import '../time/clock.dart';
import '../time/workspace_calendar.dart' show workspaceLocationOf;
import 'data/demo_money.dart';
import 'seed/demo_session_seed.dart';

/// The overrides of the Demo's sessions; [money] is the Demo business's money.
List<Override> demoSessionOverrides(DemoMoney Function(Ref ref) money) => [
  sessionResourceRepositoryProvider.overrideWith(
    (ref) => InMemorySessionResources(
      rooms: demoSessionRooms,
      practitioners: demoSessionPractitioners,
      offered: (ws, id) async =>
          (await money(ref).commercialTerms.fetchServices(
            ws,
            includeInactive: true,
          )).any((s) => s.id == id && s.session.offered),
    ),
  ),
  sessionTimetableRepositoryProvider.overrideWith(
    (ref) => InMemorySessionTimetable(
      today: () => ref.read(clockProvider).now(),
      location: () => workspaceLocationOf(
        ref.read(currentWorkspaceProvider).value?.timezone ?? 'UTC',
      ),
    ),
  ),
];
