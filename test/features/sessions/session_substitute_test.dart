// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5255 -- a practitioner asks for a substitute: in memory as 1221 keeps it (only their own session, still planned and
// not yet started; one open request per session; the same request id answering once, refused for another request; the
// session never changed), the server's answer read, the refusals said in words, and on the roster's day the action on a
// session of "Mine" still to come: a sheet sends the request once, a refusal stays in it, a lost answer is sent again
// under the same request id.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_substitute.dart';
import 'package:deskilo/features/sessions/domain/session_roster_refusal.dart';
import 'package:deskilo/features/sessions/domain/session_substitute.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _yoga = 'demo-roster-session-yoga';
const _pilates = 'demo-roster-session-pilates';
const _barre = 'demo-roster-session-barre';

InMemorySessionRoster _roster() {
  final seed = demoSessionRosters(kTestNow);
  return InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: () => kTestNow);
}

Matcher _refused(String code, [String? reason]) => isA<PostgrestException>()
    .having((e) => e.code, 'code', code)
    .having((e) => e.details, 'details', reason == null ? anything : contains('"$reason"'));

/// The first answer is lost on the way back; the request ids it was asked with are kept.
class _LosesFirst implements SessionSubstitutePort {
  _LosesFirst(this.inner, this.lost);

  /// How the first answer is lost.
  final Object lost;

  final SessionSubstitutePort inner;
  final List<String> ids = [];

  @override
  Future<SubstituteAnswer> ask(String workspaceId, {required String requestId, required String sessionId,
      required String note}) async {
    ids.add(requestId);
    final answer = await inner.ask(workspaceId, requestId: requestId, sessionId: sessionId, note: note);
    // ignore: only_throw_errors -- each way an answer is lost
    if (ids.length == 1) throw lost;
    return answer;
  }
}

Future<void> _pump(WidgetTester tester, InMemorySessionRoster roster, SessionSubstitutePort port) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: roster),
        sessionSubstitutePortProvider.overrideWithValue(port),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRoster));
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _ask(WidgetTester tester, String session, {String note = ''}) async {
  final action = _key('roster-substitute-$session');
  await tester.scrollUntilVisible(action, 200, scrollable: find.byType(Scrollable).first);
  await tester.tap(action);
  await tester.pumpAndSettle();
  if (note.isNotEmpty) await tester.enterText(find.byType(TextField).last, note);
  await tester.tap(_key('substitute-send'));
  await tester.pumpAndSettle();
}

void main() {
  group('in memory, as 1221 keeps it', () {
    test('the practitioner asks for their own session still to come; the same request answers once', () async {
      final roster = _roster();
      final port = InMemorySessionSubstitute(roster);
      final first = await port.ask('ws-1', requestId: 'r1', sessionId: _pilates, note: ' A training day ');
      final again = await port.ask('ws-1', requestId: 'r1', sessionId: _pilates, note: 'A training day');
      expect((first.replayed, again.replayed, again.eventId == first.eventId), (false, true, true));
      expect(port.asked, [(sessionId: _pilates, note: 'A training day')]);
      expect((await roster.roster('ws-1', _pilates)).practitioner, 'Inès Morel', reason: 'the session is unchanged');
    });

    test('refused: another practitioner\'s session, one under way, a second request, another request\'s id', () async {
      final port = InMemorySessionSubstitute(_roster());
      expect(port.ask('ws-1', requestId: 'r1', sessionId: _barre, note: ''),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.unknown.wire)));
      expect(port.ask('ws-1', requestId: 'r2', sessionId: _yoga, note: ''),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.started.wire)));
      await port.ask('ws-1', requestId: 'r3', sessionId: _pilates, note: '');
      expect(port.ask('ws-1', requestId: 'r4', sessionId: _pilates, note: ''),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.asked.wire)));
      expect(port.ask('ws-1', requestId: 'r3', sessionId: _pilates, note: 'else'), throwsA(_refused(DkCode.dko10)));
      expect(port.ask('ws-1', requestId: 'r5', sessionId: _pilates, note: 'x' * (substituteNoteMaxLength + 1)),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.note.wire)));
      expect(port.asked, hasLength(1));
    });

    test('a closed session is no longer planned', () async {
      final roster = _roster()..close(_pilates);
      expect(InMemorySessionSubstitute(roster).ask('ws-1', requestId: 'r1', sessionId: _pilates, note: ''),
          throwsA(_refused(DkCode.dko14, SessionRosterRefusal.notScheduled.wire)));
    });
  });

  test('the server\'s answer is read, and its new refusals decoded', () {
    final answer = SubstituteAnswer.fromJson(const {'session_id': 's1', 'event_id': 'e1', 'pending': true, 'replayed': true});
    expect((answer.sessionId, answer.eventId, answer.replayed), ('s1', 'e1', true));
    expect([for (final r in ['not_scheduled', 'started', 'asked', 'note']) SessionRosterRefusal.of(r)], [
      SessionRosterRefusal.notScheduled,
      SessionRosterRefusal.started,
      SessionRosterRefusal.asked,
      SessionRosterRefusal.note,
    ]);
  });

  testWidgets('showSubstituteSheet: the action stands on a session of "Mine" still to come, and sends the request once', (tester) async {
    final roster = _roster();
    final port = InMemorySessionSubstitute(roster);
    await _pump(tester, roster, port);
    expect(_key('roster-substitute-$_pilates'), findsOneWidget);
    expect(_key('roster-substitute-$_yoga'), findsNothing, reason: 'a session under way is not asked about');
    await _ask(tester, _pilates, note: 'A training day');
    expect(port.asked, [(sessionId: _pilates, note: 'A training day')]);
    expect(find.textContaining('request for a substitute was sent'), findsOneWidget);
    expect(_key('substitute-send'), findsNothing, reason: 'the sheet closed');

    // asked again: refused in words, the sheet stays open
    await _ask(tester, _pilates);
    expect(find.text('A substitute has already been requested for this session.'), findsOneWidget);
    expect(_key('substitute-send'), findsOneWidget);
    expect(port.asked, hasLength(1));
  });

  testWidgets('"All" offers no substitute', (tester) async {
    final roster = _roster();
    await _pump(tester, roster, InMemorySessionSubstitute(roster));
    await tester.tap(_key('roster-scope-all'));
    await tester.pumpAndSettle();
    expect(_key('roster-substitute-$_pilates'), findsNothing);
    expect(_key('roster-substitute-$_barre'), findsNothing);
  });

  for (final lost in [
    Exception('SocketException: connection reset'),
    TimeoutException('no answer'),
    const PostgrestException(message: 'Bad Gateway', code: '502'),
  ]) {
  testWidgets('a lost answer is sent again under the same request id, and the request is made once (${lost.runtimeType})', (tester) async {
    final roster = _roster();
    final inner = InMemorySessionSubstitute(roster);
    final port = _LosesFirst(inner, lost);
    await _pump(tester, roster, port);
    await _ask(tester, _pilates);
    expect(find.textContaining('Sending it again is safe'), findsOneWidget);
    await tester.tap(_key('substitute-send'));
    await tester.pumpAndSettle();
    expect(port.ids, hasLength(2));
    expect(port.ids.toSet(), hasLength(1), reason: 'the same request id');
    expect(inner.asked, hasLength(1));
    expect(_key('substitute-send'), findsNothing);
  });
  }
}
