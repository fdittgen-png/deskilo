// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Beside the date of the business stands when a record was really made, only where the business had a chosen date; a business that never
// had one is asked nothing more. And the two banners over every page of a test business.
import 'package:deskilo/app/demo_workspace_clock.dart';
import 'package:deskilo/app/shell/chosen_date_banner.dart';
import 'package:deskilo/app/shell/development_banner.dart';
import 'package:deskilo/app/system_date_wiring.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/real_moment.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/ui/real_moment_line.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/mock_providers.dart';
import '../helpers/pump_app.dart';

/// Answers when a record was really made and counts how often it was asked.
class _Server extends DemoWorkspaceClockRepository {
  _Server() : super(now: () => kTestNow, timezone: 'Europe/Paris');

  final asked = <(MadeRecord, String)>[];

  @override
  Future<DateTime?> madeAt(String workspaceId, MadeRecord record, String id) async {
    asked.add((record, id));
    return DateTime.utc(2026, 12, 30, 13, 3);
  }
}

/// The test business of the fixture.
FakeWorkspaceRepository _testBusiness() {
  final all = FakeWorkspaceRepository.withWorkspace();
  all.workspaces[0] = all.workspaces[0].copyWith(environment: 'dev');
  return all;
}

/// Shows [child] in the business of the fixture, which had a chosen date where [dated].
Future<void> _pump(WidgetTester tester, _Server server, Widget child, {required bool dated}) async {
  await pumpApp(tester, Scaffold(body: child), size: const Size(400, 900), overrides: [
    ...standardTestOverrides(workspaceClocks: server, workspace: _testBusiness()),
    businessHadDateProvider.overrideWithValue(dated),
    realMomentFromApp,
    workspaceClockProvider.overrideWith((ref, id) async => (clock: await server.read(id), heard: kTestNow)),
  ]);
  await tester.pumpAndSettle();
}

/// The four places the line stands in.
const _lines = Column(children: [
  RealMomentLine.invoice(workspaceId: 'ws-1', id: 'i'),
  RealMomentLine.customerOrder(workspaceId: 'ws-1', id: 'o'),
  RealMomentLine.onlinePayment(workspaceId: 'ws-1', id: 'p'),
  RealMomentLine.booking(workspaceId: 'ws-1', id: 'b'),
]);

void main() {
  setUpAll(() => WorkspaceTime.install('Europe/Berlin'));

  testWidgets('each record says when it was really made, on the clock of the business', (tester) async {
    final server = _Server();
    await _pump(tester, server, _lines, dated: true);
    expect(find.textContaining(RegExp(r'^Really made on .*2026, (14:03|2:03.PM)$')), findsNWidgets(4));
    expect(server.asked, [(MadeRecord.invoice, 'i'), (MadeRecord.order, 'o'), (MadeRecord.onlinePayment, 'p'), (MadeRecord.booking, 'b')]);
  });

  testWidgets('a business that never had a chosen date is asked nothing and shows nothing more', (tester) async {
    final server = _Server();
    await _pump(tester, server, _lines, dated: false);
    expect(server.asked, isEmpty);
    expect(find.byKey(const ValueKey('really-made')), findsNothing);
  });

  testWidgets('the page of a booking carries the line', (tester) async {
    final server = _Server(), start = kTestNow.add(const Duration(hours: 1));
    final booking = Reservation(id: 'res-1', workspaceId: 'ws-1', seatId: 'seat-4', memberId: 'member-1',
        startsAt: start, endsAt: start.add(const Duration(hours: 2)), status: ReservationStatus.reserved);
    await _pump(tester, server, SingleChildScrollView(child: ReservationDetailSheet(reservation: booking)), dated: true);
    expect(find.byKey(const ValueKey('really-made')), findsOneWidget);
    expect(server.asked, [(MadeRecord.booking, 'res-1')]);
  });

  testWidgets('a test business on a chosen date has both banners; back in real time only that of the test business', (tester) async {
    final server = _Server();
    await server.choose('ws-1', DateTime(2026, 1, 31, 16, 30), revision: 0);
    await _pump(tester, server, const DevelopmentBanner(child: SizedBox()), dated: true);
    final test = tester.getTopLeft(find.byIcon(Icons.science_outlined)).dy;
    expect(tester.getTopLeft(find.byKey(const ValueKey('chosen-date-banner'))).dy, greaterThan(test));
    await tester.tap(find.byKey(const ValueKey('chosen-date-banner-reset')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('chosen-date-reset-yes')));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.science_outlined), findsOneWidget);
    expect(find.descendant(of: find.byType(ChosenDateBanner), matching: find.byType(Text)), findsNothing);
  });
}
