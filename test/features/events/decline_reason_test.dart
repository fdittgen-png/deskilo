// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Declining a request with words: the owner writes them on the request, whoever asked reads them where they read the
// request, and a decline without words is the call every server knows.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/sweep_throttle.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/text/text_limits.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/data/supabase_event_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/widgets/pending_decisions_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/content_range.dart';
import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// Taps [name] and lets the page answer.
Future<void> _tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(_k(name));
  await tester.tap(_k(name));
  await _settle(tester);
}

/// Lets what runs come to rest.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Opens [route] of the Demo as [persona].
Future<void> _visit(WidgetTester tester, DemoJourney journey, DemoPersona persona, String route) async {
  await tester.pumpWidget(const SizedBox.shrink());
  journey.root.read(demoSessionControllerProvider.notifier).viewAs(persona);
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp))).read(routerProvider).go(route);
  await _settle(tester);
}

/// A request of [type] another member asked for.
WorkspaceEvent _request(EventType type) => WorkspaceEvent(
  id: 'asked',
  workspaceId: 'ws-1',
  type: type,
  action: EventAction.submitted,
  status: EventStatus.pending,
  actorMemberId: 'member-2',
  subjectMemberId: 'member-2',
  payload: const {'amount_cents': 1000},
  createdAt: kTestNow.subtract(const Duration(minutes: 1)),
);

/// Counts which of the two calls answered a request; a server from before the words knows only [respond].
class _Calls extends FakeEventRepository {
  _Calls({this.knowsWords = true});

  final bool knowsWords;
  final calls = <String>[];

  @override
  Future<void> respond(String eventId, {required bool accept}) {
    calls.add(accept ? 'accept' : 'decline');
    return super.respond(eventId, accept: accept);
  }

  @override
  Future<void> decline(String eventId, String reason) {
    if (!knowsWords) {
      throw const PostgrestException(message: 'Could not find the function decline_event_v1', code: PgCode.pgrstFunctionNotFound);
    }
    calls.add('words');
    return super.decline(eventId, reason);
  }
}

/// The request alone on a page over [events].
Future<void> _pumpRequest(WidgetTester tester, _Calls events, EventType type) async {
  final request = _request(type);
  events.events.add(request);
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: PendingDecisionsSection(pending: [request]))),
    overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), events: events),
  );
  await _settle(tester);
}

void main() {
  testWidgets('the owner declines a waiting time with words, and the member reads them on the page Time', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1000, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    final asked = journey.fixture.events.events.singleWhere((e) => e.type == EventType.projectTime && e.isPending).id;
    await _visit(tester, journey, DemoPersona.owner, Routes.events);
    // who, how long, on what, when and the words, and no amount
    expect(find.textContaining(RegExp(r'^Bruno .*1 h 30 min.*Open house.*Signs for the entrance')), findsOneWidget);
    await _tap(tester, 'pending-decisions-section-event-reject-$asked');
    await tester.enterText(_k('decline-reason'), 'Which entrance?');
    await _tap(tester, 'decline-send');
    expect(_k('decline-reason'), findsNothing);
    expect(find.text('Reason: Which entrance?'), findsOneWidget, reason: 'whoever decided reads it on the request');

    await _visit(tester, journey, DemoPersona.member, Routes.memberTime);
    expect(find.text('Reason: Which entrance?'), findsOneWidget);
    await _visit(tester, journey, DemoPersona.member, Routes.events);
    expect(find.text('Reason: Which entrance?'), findsOneWidget, reason: 'whoever asked reads it on the request');
  });

  for (final type in [EventType.projectTime, EventType.expense]) {
    testWidgets('a ${type.dbName} request is declined with words, and without them by the call every server knows', (
      tester,
    ) async {
      final events = _Calls();
      await _pumpRequest(tester, events, type);
      await _tap(tester, 'pending-decisions-section-event-reject-asked');
      expect(events.calls, isEmpty, reason: 'the field is offered first');
      await tester.enterText(_k('decline-reason'), '  Please say more  ');
      await _tap(tester, 'decline-send');
      expect(events.calls.first, 'words');
      expect(events.decisions.single.reason, 'Please say more');

      final old = _Calls(knowsWords: false);
      await _pumpRequest(tester, old, type);
      await _tap(tester, 'pending-decisions-section-event-reject-asked');
      await tester.enterText(_k('decline-reason'), '   ');
      await _tap(tester, 'decline-send');
      expect(old.calls, ['decline']);
      expect(old.events.single.status, EventStatus.rejected);
      expect(old.decisions.single.reason, isNull);
    });
  }

  testWidgets('a server without the words says so, keeps what was written, and the request waits', (tester) async {
    final old = _Calls(knowsWords: false);
    await _pumpRequest(tester, old, EventType.expense);
    await _tap(tester, 'pending-decisions-section-event-reject-asked');
    await tester.enterText(_k('decline-reason'), 'Please say more');
    await _tap(tester, 'decline-send');
    expect(old.events.single.isPending, isTrue);
    expect(find.textContaining('Decline without a reason'), findsOneWidget);
    expect(find.text('Please say more'), findsOneWidget);
    await _tap(tester, 'decline-cancel');
    expect(_k('decline-reason'), findsNothing);
    expect(_k('pending-decisions-section-event-accept-asked'), findsOneWidget);
    expect(old.calls, isEmpty);
  });

  test('the words go to their own call and come back with the decision; an older row has none', () async {
    final sent = <(String, Object?)>[];
    final client = SupabaseClient(
      'https://events.example',
      'anon',
      httpClient: MockClient((r) async {
        final call = r.url.pathSegments.last;
        if (r.method == 'POST') sent.add((call, jsonDecode(r.body)));
        final rows = [
          for (final (i, reason) in ['Which one?', null].indexed)
            {
              'id': 'd-$i',
              'event_id': 'e-1',
              'member_id': 'm-1',
              'decision': 'reject',
              'decided_by_system': false,
              'decided_at': '2026-02-0${i + 1}T09:00:00Z',
              'reason': ?reason,
            },
        ];
        return http.Response(
          r.method == 'POST' ? 'null' : jsonEncode(rows),
          200,
          headers: {'content-type': 'application/json', ...contentRange(rows.length)},
          request: r,
        );
      }),
      authOptions: const AuthClientOptions(autoRefreshToken: false),
    );
    addTearDown(client.dispose);
    final repository = SupabaseEventRepository(
      client,
      sweeps: SweepThrottle(clock: FixedClock(kTestNow), interval: () => Duration.zero),
    );
    await repository.decline('e-1', 'Which one?');
    await repository.respond('e-1', accept: false);
    expect(sent.map((c) => c.$1), ['decline_event_v1', 'respond_to_event']);
    expect(sent.first.$2, {'p_event_id': 'e-1', 'p_reason': 'Which one?'});
    expect(sent.last.$2, {'p_event_id': 'e-1', 'p_accept': false});
    final decisions = (await repository.fetchDecisions('ws-1', ['e-1']))['e-1']!;
    expect([for (final d in decisions) d.reason], ['Which one?', null]);
    expect(TextLimits.declineReason, 500);
  });
}
