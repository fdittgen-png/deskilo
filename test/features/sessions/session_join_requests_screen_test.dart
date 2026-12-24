// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A class joined on request, on the screens: on a phone the person asks to join Advanced inversions with a message,
// sees it waiting for the studio and withdraws it; whoever decides accepts a request, or declines one with a reason
// (one too long is said under its field); at the desk the waiting requests stand beside the day's classes, and a
// session's own way to join is set from its people. Each sheet and question also opens from its own opener.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/session_join_requests.dart';
import 'package:deskilo/features/sessions/presentation/session_join_request_acts.dart';
import 'package:deskilo/features/sessions/presentation/session_join_requests_panel.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

const _phone = Size(390, 844);
const _desk = Size(1440, 900);
const _class = classOnRequestId;
const _open = 'demo-join-request-open';

/// The app on [route], with the Demo's book and requests; the person decides requests when [decides].
Future<({DemoSessionBooking book, DemoSessionJoinRequests requests})> _pump(
  WidgetTester tester, {
  required Size size,
  required String route,
  bool decides = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final book = classBook(() => kTestNow);
  late ProviderContainer container;
  final requests = DemoSessionJoinRequests(
    book,
    me: () => container.read(myMemberProvider).value?.id ?? '',
    decides: () => decides,
    now: () => kTestNow,
  );
  final seed = demoSessionRosters(kTestNow);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionBooking: book,
          sessionJoinRequests: requests,
          sessionRoster: InMemorySessionRoster(
            sessions: seed.sessions,
            mine: seed.mine,
            now: () => kTestNow,
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  container = ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
  );
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push(route),
  );
  await tester.pumpAndSettle();
  return (book: book, requests: requests);
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Brings [finder] into view in the page's last vertical list (the classes; a filter and a menu scroll too).
Future<void> _scrollTo(WidgetTester tester, Finder finder) async {
  final list = find
      .byWidgetPredicate(
        (w) =>
            w is Scrollable &&
            axisDirectionToAxis(w.axisDirection) == Axis.vertical,
      )
      .last;
  await tester.scrollUntilVisible(finder, 200, scrollable: list);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'at 390: the person asks to join with a message, sees it waiting for the studio, and withdraws it',
    (tester) async {
      final pumped = await _pump(
        tester,
        size: _phone,
        route: Routes.sessionBooking,
      );
      await _scrollTo(tester, _key('session-ask-$_class'));
      expect(
        find.descendant(
          of: _key('session-$_class'),
          matching: find.textContaining('Joined on request'),
        ),
        findsOneWidget,
      );

      await _tap(tester, _key('session-ask-$_class'));
      expect(find.text('Ask to join Advanced inversions'), findsOneWidget);
      expect(_key('session-request-body'), findsOneWidget);
      await tester.enterText(
        find.descendant(
          of: _key('session-request-message'),
          matching: find.byType(TextField),
        ),
        'I practise forearm stands.',
      );
      await _tap(tester, _key('session-request-send'));
      expect(
        find.text('Your request was sent: the studio will answer it'),
        findsOneWidget,
      );
      final sent = (await pumped.requests.mine('ws-1')).single;
      expect(sent.message, 'I practise forearm stands.');
      expect(sent.waits, isTrue);

      await _scrollTo(tester, _key('session-withdraw-$_class'));
      expect(
        find.descendant(
          of: _key('session-$_class'),
          matching: find.textContaining('Waiting for the studio'),
        ),
        findsOneWidget,
      );
      await _tap(tester, _key('session-withdraw-$_class'));
      expect(find.text('Withdraw your request?'), findsOneWidget);
      await _tap(tester, _key('session-request-withdraw-confirm'));
      // its notice waits behind the one of the request sent
      expect(
        pumped.requests.all.singleWhere((r) => r.id == sent.id).state,
        JoinRequestState.withdrawn,
      );
      await _scrollTo(tester, _key('session-ask-$_class'));
      expect(
        _key('session-ask-$_class'),
        findsOneWidget,
        reason: 'asked for again, it is a new request',
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'at 390: whoever decides accepts a waiting request, and the person is booked',
    (tester) async {
      final pumped = await _pump(
        tester,
        size: _phone,
        route: Routes.sessionRoster,
        decides: true,
      );
      expect(_key('session-request-$_open'), findsOneWidget);
      expect(find.text('Tom Ellis'), findsOneWidget);
      expect(find.text('“I practise forearm stands at home.”'), findsOneWidget);
      await _tap(tester, _key('session-request-accept-$_open'));
      expect(find.text('Tom Ellis is booked'), findsOneWidget);
      expect(
        _key('session-request-$_open'),
        findsNothing,
        reason: 'an answered request no longer waits',
      );
      expect(pumped.book.sessionOf(_class)!.taken, 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'at 390: a decline says a reason too long under its field, then declines with the reason',
    (tester) async {
      final pumped = await _pump(
        tester,
        size: _phone,
        route: Routes.sessionRoster,
        decides: true,
      );
      await _tap(tester, _key('session-request-decline-$_open'));
      expect(find.text('Decline Tom Ellis’s request'), findsOneWidget);
      final field = find.descendant(
        of: _key('session-request-reason'),
        matching: find.byType(TextField),
      );
      await tester.enterText(field, 'x' * (declineReasonMax + 1));
      await _tap(tester, _key('session-request-decline-submit'));
      expect(
        find.text('The reason may hold at most 500 characters.'),
        findsOneWidget,
      );
      expect(
        pumped.requests.all.singleWhere((r) => r.id == _open).waits,
        isTrue,
        reason: 'nothing was sent',
      );

      await tester.enterText(field, 'Full of beginners this week.');
      await _tap(tester, _key('session-request-decline-submit'));
      expect(find.text('Tom Ellis’s request was declined'), findsOneWidget);
      final declined = pumped.requests.all.singleWhere((r) => r.id == _open);
      expect(
        (declined.state, declined.reason),
        (JoinRequestState.declined, 'Full of beginners this week.'),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    "at 1440: the desk lists the waiting requests beside the day, and a session's way to join is set",
    (tester) async {
      final pumped = await _pump(
        tester,
        size: _desk,
        route: Routes.sessionRoster,
        decides: true,
      );
      final panel = _key('session-requests-all');
      expect(panel, findsOneWidget);
      expect(
        find.descendant(
          of: panel,
          matching: find.textContaining('Advanced inversions'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: panel,
          matching: _key('session-request-accept-$_open'),
        ),
        findsOneWidget,
      );
      expect(
        tester.getSize(panel).width,
        lessThanOrEqualTo(400),
        reason: 'in the day\'s list beside the people',
      );

      // a class of the day: its people beside the list, its way to join above them
      await _tap(tester, _key('roster-session-demo-roster-session-pilates'));
      expect(_key('session-join-mode-follows'), findsOneWidget);
      expect(
        find.text('As its service sets it (Book a place)'),
        findsOneWidget,
      );
      await _tap(tester, _key('session-join-mode-follows'));
      await tester.tap(find.text('On request').last);
      await tester.pumpAndSettle();
      expect(find.text('Way to join: On request'), findsOneWidget);
      expect(_key('session-join-mode-request'), findsOneWidget);
      expect(
        (await pumped.requests.joinModeOf(
          'ws-1',
          'demo-roster-session-pilates',
        )).own,
        SessionJoinMode.request,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'each sheet and question opens from its own opener, and closes changing nothing',
    (tester) async {
      final pumped = await _pump(
        tester,
        size: _phone,
        route: Routes.sessionRoster,
        decides: true,
      );
      final panel = tester.element(find.byType(SessionJoinRequestsPanel).first);
      final open = pumped.requests.all.singleWhere((r) => r.id == _open);
      Future<void> close(String key) async {
        Navigator.of(tester.element(_key(key))).pop();
        await tester.pumpAndSettle();
      }

      // each opener, left open while the surface is read, then the surface closed without an answer
      final openers = <(Future<void> Function(), String)>[
        (
          () => JoinRequestActs.ask(
            panel,
            workspaceId: 'ws-1',
            memberId: 'member-2',
            session: pumped.book.sessionOf(_class)!,
          ),
          'session-request-send',
        ),
        (
          () => JoinRequestActs.withdraw(
            panel,
            panel as WidgetRef,
            workspaceId: 'ws-1',
            memberId: open.memberId,
            request: open,
            spoken: open.service,
          ),
          'session-request-keep',
        ),
        (
          () => JoinRequestDecisions.decline(
            panel,
            workspaceId: 'ws-1',
            request: open,
          ),
          'session-request-reason',
        ),
      ];
      for (final (opener, key) in openers) {
        unawaited(opener());
        await tester.pumpAndSettle();
        expect(_key(key), findsOneWidget);
        await close(key);
      }

      expect(
        pumped.requests.all.singleWhere((r) => r.id == _open).state,
        JoinRequestState.requested,
      );
    },
  );
}
