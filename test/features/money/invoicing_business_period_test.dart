// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4949 -- the month to close is the one before the BUSINESS's today, on its own calendar, whatever the device's
// zone: at 2026-05-01 00:30 in Paris it is still 30 April in New York, so a Paris business closes April and a New
// York one March.
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

Future<String> _periodFor(String timezone) async {
  final calendar = WorkspaceCalendar(
    timezone: timezone,
    openWeekdays: const [1, 2, 3, 4, 5],
    workHours: WorkHours.defaults,
    closures: const [],
  );
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(
        clock: FixedClock(DateTime.utc(2026, 4, 30, 22, 30)),
      ), // 00:30 on 1 May in Paris
      businessDateOfProvider.overrideWithValue(calendar.dateOf),
    ],
  );
  addTearDown(container.dispose);
  return (await container.read(invoicingOverviewProvider.future)).period;
}

void main() {
  test('a Paris business closes April', () async {
    expect(await _periodFor('Europe/Paris'), '2026-04');
  });
  test(
    'a New York business, where it is still 30 April, closes March',
    () async {
      expect(await _periodFor('America/New_York'), '2026-03');
    },
  );
}
