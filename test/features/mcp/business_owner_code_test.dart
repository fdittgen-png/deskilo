// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner's two steps in the list of the people of a business that moved: a new code for somebody who has not come, and the end of the
// membership of a wrong person. And what the person whose membership was ended reads.
import 'dart:convert';

import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/mcp/presentation/business_move_screen.dart';
import 'package:deskilo/features/mcp/presentation/member_before_screen.dart';
import 'package:deskilo/features/mcp/presentation/widgets/business_move_person.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/workspace/domain/business_move_people.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_join_page.dart';
import 'package:deskilo/features/workspace/presentation/widgets/ended_access.dart';
import 'package:deskilo/features/workspace/providers/ended_access_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../features/me/me_app.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

/// Shows [page] over a server that answers as [server] does.
Future<void> _open(WidgetTester tester, Widget page, FakeBusinessMoveRepository server, {Size size = const Size(390, 844), Locale? locale, double? textScale}) async {
  await pumpApp(tester, page, size: size, locale: locale, textScale: textScale, overrides: [
    ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server),
    moveAsksSecondFactorProvider.overrideWithValue(false),
  ]);
  await tester.pumpAndSettle();
}

/// Brings [key] into sight and presses it.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// A refusal of the owner's step with its [reason].
PostgrestException _refused(String reason, [String more = '']) =>
    PostgrestException(message: 'no', code: DkCode.dkr36, details: '{"reason": "$reason"$more}');

void main() {
  test('rights, a waiting code, the end and the history are read as the server writes them', () {
    final moved = movedPeopleFromJson(jsonDecode('{"arrived": true, "people": [{"member_id": "m", "name": "Anna", "how": "without_code", "rooms": ["live"], '
        '"status": "active", "rights": true, "code_until": null, "other_at": "2026-12-02T10:00:00Z", "undo_until": "2027-01-01T10:00:00Z"}], '
        '"ended": [{"name": "Ben", "ended_at": "2026-12-03T10:00:00Z", "reason": "the wrong person"}]}'))!;
    expect(moved.people.single, isA<MovedPerson>()
        .having((p) => p.rights, 'rights', true)
        .having((p) => p.somebodyElse, 'somebody else', true)
        .having((p) => p.codeUntil, 'code', isNull)
        .having((p) => p.endUntil, 'end', DateTime.utc(2027, 1, 1, 10)));
    expect(moved.ended.single.reason, 'the wrong person');
  });

  testWidgets('a new code is made after the warning, shown once, and the list says that it waits', (tester) async {
    final server = FakeBusinessMoveRepository();
    await _open(tester, const BusinessMoveScreen(), server);
    expect(_key('move-person-new-code-demo-moved-1'), findsNothing, reason: 'who has come needs none');
    expect(find.byType(BusinessMovePerson), findsNWidgets(5));
    await _press(tester, 'move-person-new-code-demo-moved-5');
    expect(_key('move-code-rights'), findsOneWidget);
    expect(find.byType(MoveNewCodeDialog), findsOneWidget);
    expect(server.codesMade, isEmpty, reason: 'nothing is made before the owner agrees');
    await _press(tester, 'move-code-make');
    expect(tester.widget<SelectableText>(_key('move-code')).data, 'c41d 7e90 ab33 58f2 6d0b 9e17 f5a2 c864');
    expect(find.textContaining('Nov 12, 2026'), findsOneWidget);
    await _press(tester, 'move-code-done');
    expect(find.textContaining('c41d'), findsNothing);
    expect(tester.widget<Text>(_key('move-person-code-demo-moved-5')).data, contains('Nov 12, 2026'));
    await _press(tester, 'move-person-new-code-demo-moved-3');
    expect(_key('move-code-rights'), findsNothing);
    expect(server.codesMade, ['demo-moved-5']);
  });

  testWidgets('a refused code is said in words, and the next try goes through', (tester) async {
    final server = FakeBusinessMoveRepository()..ownerRefused = _refused('taken');
    await _open(tester, const BusinessMoveScreen(), server);
    await _press(tester, 'move-person-new-code-demo-moved-3');
    await _press(tester, 'move-code-make');
    expect(find.descendant(of: _key('move-code-problem'), matching: find.textContaining('come for this person meanwhile')), findsOneWidget);
    server.ownerRefused = null;
    await _press(tester, 'move-code-make');
    expect(_key('move-code'), findsOneWidget);
  });

  testWidgets('the owner reads what ends for good before the press, gives a reason, and it stands in the history', (tester) async {
    final server = FakeBusinessMoveRepository();
    await _open(tester, const BusinessMoveScreen(), server);
    expect(_key('move-person-other-demo-moved-2'), findsOneWidget);
    expect(_key('move-person-end-demo-moved-4'), findsNothing, reason: 'the owner is not ended');
    await _press(tester, 'move-person-end-demo-moved-2');
    expect(find.byType(MoveEndDialog), findsOneWidget);
    expect(tester.widget<Text>(_key('move-end-for-good')).data, contains('never comes back'));
    expect(find.textContaining('make new ones'), findsOneWidget, reason: 'the badges');
    server.ownerRefused = _refused('reason_missing');
    await _press(tester, 'move-end-submit');
    expect(find.descendant(of: _key('move-end-problem'), matching: find.textContaining('why this membership ends')), findsOneWidget);
    expect(server.ended, isEmpty);
    server.ownerRefused = null;
    await tester.enterText(_key('move-end-reason'), ' the wrong Jonas ');
    await _press(tester, 'move-end-submit');
    expect(_key('move-end-for-good'), findsNothing);
    expect(find.descendant(of: _key('move-ended-0'), matching: find.textContaining('Nov 5, 2026. the wrong Jonas')), findsOneWidget);
    expect(_key('move-person-new-code-demo-moved-2'), findsOneWidget, reason: 'a new code is the way in now');
    expect(_key('move-person-end-demo-moved-2'), findsNothing);
  });

  testWidgets('the person reads one neutral sentence, and nobody else reads anything', (tester) async {
    final server = FakeBusinessMoveRepository()..endedFor = ['Nordlicht'];
    await _open(tester, const MemberBeforeScreen(), server);
    expect(find.text('Nordlicht: The business has ended this membership. If that is a mistake, ask the business.'), findsOneWidget);
    await _open(tester, const Material(child: EndedAccess()), FakeBusinessMoveRepository());
    expect(_key('ended-access-0'), findsNothing);
  });

  testWidgets('the sentence also stands where somebody without a business joins one', (tester) async {
    final code = TextEditingController();
    addTearDown(code.dispose);
    await _open(tester, OnboardingJoinPage(actions: const [], modeSwitch: const SizedBox(), code: code, navigation: null),
        FakeBusinessMoveRepository()..endedFor = ['Nordlicht', 'Altbau']);
    expect(find.textContaining('The business has ended this membership'), findsNWidgets(2));
  });

  for (final shell in [true, false]) {
    testWidgets('and first on the Me home, ${shell ? 'as an overview' : 'as a list'}', (tester) async {
      final router = await pumpMeApp(tester, extraOverrides: [
        personalShellEnabledProvider.overrideWithValue(shell),
        endedAccessProvider.overrideWith((ref) async => ['Nordlicht']),
      ]);
      await goTo(tester, router, '/me');
      expect(_key('ended-access-0'), findsOneWidget);
    });
  }

  for (final width in [390.0, 1440.0]) {
    testWidgets('the list and both dialogs hold German and large text at ${width.toInt()} px', (tester) async {
      final server = FakeBusinessMoveRepository()
        ..ended = [EndedMembership(name: 'Ben', endedAt: DateTime.utc(2026, 11, 5), reason: 'die falsche Person ' * 8)];
      await _open(tester, const BusinessMoveScreen(), server, size: Size(width, 900), locale: const Locale('de'), textScale: 2);
      await _press(tester, 'move-person-new-code-demo-moved-5');
      await _press(tester, 'move-code-make');
      expect(_key('move-code'), findsOneWidget);
      await _press(tester, 'move-code-done');
      await _press(tester, 'move-person-end-demo-moved-2');
      expect(_key('move-end-for-good'), findsOneWidget);
      await tester.ensureVisible(_key('move-end-submit'));
      expect(tester.takeException(), isNull);
    });
    testWidgets('the notice holds German and large text at ${width.toInt()} px', (tester) async {
      await _open(tester, const MemberBeforeScreen(), FakeBusinessMoveRepository()..endedFor = ['Coworking am alten Güterbahnhof Nordlicht'],
          size: Size(width, 900), locale: const Locale('de'), textScale: 2);
      expect(_key('ended-access-0'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
