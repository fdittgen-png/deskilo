// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the dates of a period of the person's own calendar (whether it is offered and where it is read from are
// in me_providers.dart, which the Demo overrides).
//
// `meCalendar` is a platform flag read from the registry the installation serves, as `personalShell` is
// (personal_shell_providers.dart): the person's layer is the installation's decision, never the business in view. The
// Demo's installation states it on (its overrides).
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/me_calendar.dart';
import 'me_providers.dart';

export 'me_providers.dart' show meCalendarEnabledProvider, meCalendarRepositoryProvider;

/// A period of the calendar: its first instant, and the instant after its last.
typedef MeCalendarPeriod = ({DateTime from, DateTime to});

/// Every date of a period, for the person only.
final meCalendarProvider = FutureProvider.autoDispose.family<List<MeCalendarItem>, MeCalendarPeriod>(
  (ref, period) => readMeCalendar(ref.watch(meCalendarRepositoryProvider), period.from, period.to),
  retry: (_, _) => null,
);
