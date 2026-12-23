// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business's cancel sheet on the roster (BusinessCancelSheet.open): a booked place of a session still to come is cancelled for the business
// and leaves the roster; on arrhes the sheet prefills a compensation equal to them, refuses more and sends what was
// lowered; a session already started offers no business cancel.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/business_cancel.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _pilates = 'demo-roster-session-pilates';
const _louis = 'demo-roster-booking-louis';

/// A server that offers paid arrhes of 15.00 and records what the sheet sent.
class _ArrhesPort implements BusinessCancelPort {
  final sent = <int>[];

  @override
  Future<BusinessCancelOffer> offer(String workspaceId, {required String bookingId}) async => BusinessCancelOffer(
    bookingId: bookingId,
    arrhes: true,
    compensationMinor: 1500,
    depositState: 'paid',
    depositMinor: 1500,
    currency: 'EUR',
  );

  @override
  Future<BusinessCancelAnswer> cancel(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required int compensationMinor,
  }) async {
    sent.add(compensationMinor);
    return BusinessCancelAnswer(bookingId: bookingId, late: false, side: 'business', compensationInvoiceId: 'credit-1');
  }
}

Future<InMemorySessionRoster> _pump(WidgetTester tester, {String session = _pilates, BusinessCancelPort? port}) async {
  tester.view.physicalSize = const Size(1024, 1366);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seed = demoSessionRosters(kTestNow);
  final roster = InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: () => kTestNow);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        if (port != null) businessCancelPortProvider.overrideWithValue(port),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRosterOf(session)));
  await tester.pumpAndSettle();
  return roster;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a booked place still to come is cancelled for the business and leaves the roster', (tester) async {
    final roster = await _pump(tester);
    await _tap(tester, _key('roster-business-cancel-$_louis'));
    expect(_key('business-cancel-body'), findsOneWidget);
    expect(_key('business-cancel-compensation'), findsNothing, reason: 'no arrhes: nothing more is offered');
    await _tap(tester, _key('business-cancel-submit'));
    expect(find.text("Louis Fabre's booking is cancelled."), findsOneWidget);
    expect(roster.sessionOf(_pilates)!.places.any((p) => p.bookingId == _louis), isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on arrhes the compensation is prefilled with them, refused above them, and sent as lowered', (tester) async {
    final port = _ArrhesPort();
    await _pump(tester, port: port);
    await _tap(tester, _key('roster-business-cancel-$_louis'));
    expect(_key('business-cancel-deposit'), findsOneWidget);
    final field = find.descendant(of: _key('business-cancel-compensation'), matching: find.byType(EditableText));
    expect(tester.widget<EditableText>(field).controller.text, '15.00');
    await tester.enterText(field, '20.00');
    await _tap(tester, _key('business-cancel-submit'));
    expect(find.textContaining('At most'), findsWidgets);
    expect(port.sent, isEmpty, reason: 'more than the arrhes is never sent');
    await tester.enterText(field, '12.00');
    await _tap(tester, _key('business-cancel-submit'));
    expect(port.sent, [1200]);
    expect(find.text("Louis Fabre's booking is cancelled and the compensation is credited."), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a session already under way offers no business cancel', (tester) async {
    await _pump(tester, session: 'demo-roster-session-yoga');
    expect(_key('roster-place-demo-roster-booking-jade'), findsOneWidget);
    expect(_key('roster-business-cancel-demo-roster-booking-jade'), findsNothing);
  });
}
