// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the dates of a period of the person's own calendar (whether it is offered and where it is read from are
// in me_providers.dart, which the Demo overrides).
//
// `meCalendar` is a platform flag read from the registry the installation serves, as `personalShell` is
// (personal_shell_providers.dart): the person's layer is the installation's decision, never the business in view. The
// Demo's installation states it on (its overrides).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/backend_settings.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/providers/workspace_core_providers.dart';
import '../application/me_calendar_feed_commands.dart';
import '../application/me_meeting_commands.dart';
import '../domain/me_calendar.dart';
import '../domain/me_calendar_feed.dart';
import '../domain/me_meeting.dart';
import 'me_providers.dart';

export 'me_providers.dart'
    show
        meCalendarEnabledProvider,
        meCalendarFeedRepositoryProvider,
        meCalendarRepositoryProvider,
        meFunctionShownProvider,
        meMeetingRepositoryProvider;

/// #5224 -- the zone of each business the person belongs to, by id: a date of another zone says its time there.
final meCalendarZonesProvider = Provider.autoDispose<Map<String, String>>(
  (ref) => {
    for (final w in ref.watch(myWorkspacesProvider).value ?? const <Workspace>[]) // empty-ok: no business read, no other clock to name
      w.id: w.timezone,
  },
);

/// A period of the calendar: its first instant, and the instant after its last.
typedef MeCalendarPeriod = ({DateTime from, DateTime to});

/// Every date of a period, for the person only.
final meCalendarProvider = FutureProvider.autoDispose.family<List<MeCalendarItem>, MeCalendarPeriod>(
  (ref, period) => readMeCalendar(ref.watch(meCalendarRepositoryProvider), period.from, period.to),
  retry: (_, _) => null,
  name: 'meCalendarProvider',
);

/// #4735 M2 -- the person's calendar address, as the server tells it.
final meCalendarFeedProvider = FutureProvider.autoDispose<MeCalendarFeed>(
  (ref) => ref.watch(meCalendarFeedRepositoryProvider).read(),
  retry: (_, _) => null,
  name: 'meCalendarFeedProvider',
);

/// #4735 M2 -- the backend the address is served from (empty in the Demo and in tests: no address to copy).
final meCalendarFeedBackendProvider = Provider<String>((ref) => ref.watch(bootedBackendUrlProvider));

/// #4735 M2 -- what the person does with their calendar address.
final meCalendarFeedCommandsProvider = Provider<MeCalendarFeedCommands>(
  (ref) => MeCalendarFeedCommands(ref.watch(meCalendarFeedRepositoryProvider)),
);

/// #4829 -- the address's busy word follows the language the app is shown in: checked once a session for each word,
/// renamed only when it differs. A failed read is tried again the next session (nothing else waits on it).
final meCalendarFeedFollowsProvider = FutureProvider.family<bool, String>(
  (ref, busyWord) => ref.read(meCalendarFeedCommandsProvider).follow(busyWord: busyWord),
  retry: (_, _) => null,
  name: 'meCalendarFeedFollowsProvider',
);

/// #4735 M3 -- a meeting as the person may see it.
final meMeetingProvider = FutureProvider.autoDispose.family<MeMeeting, String>(
  (ref, id) => ref.watch(meMeetingRepositoryProvider).read(id),
  retry: (_, _) => null,
  name: 'meMeetingProvider',
);

/// #4735 M3 -- what the person does with a meeting.
final meMeetingCommandsProvider = Provider<MeMeetingCommands>(
  (ref) => MeMeetingCommands(ref.watch(meMeetingRepositoryProvider)),
);
