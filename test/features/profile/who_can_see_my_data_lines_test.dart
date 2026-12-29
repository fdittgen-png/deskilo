// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The lines of "Who can see my data": each names the people the server names, a line that does not apply is not there,
// an answer of a server that does not know the newer lines shows the ones it knows, and one line leads to the
// assistants.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/calendar/domain/calendar_repository.dart';
import 'package:deskilo/features/calendar/presentation/widgets/access_sheet.dart';
import 'package:deskilo/features/profile/presentation/screens/privacy_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_calendar_repository.dart';
import '../../helpers/fake_floor_plan_repository.dart';
import '../../helpers/mock_providers.dart';

/// What a server that knows every line answers a person whom each of them concerns.
const _whole = {
  'finances': ['m-ada', 'm-nameless'],
  'members_admin': ['m-ada'],
  'negotiations': ['m-ada'],
  'profile': <String>[],
  'reservations': 'all_members',
  'messages': 'participants_only',
  'billing_documents': ['Olga OUTSIDE', ''],
  'personal': ['m-ada', 'm-carl'],
  'pay': <String>[],
  'client_records': ['m-pia'],
};

/// The lines a server of before the newer ones sends.
const _known = ['finances', 'members_admin', 'negotiations', 'profile', 'reservations', 'messages'];

/// The keys of the lines that only a newer server sends.
const _newer = ['access-rule-outside', 'access-rule-personal', 'access-rule-pay', 'access-rule-client-records'];

/// A business the person belongs to that is not the open one.
const _other = (id: 'w-other', name: 'Other House', test: false);

Finder _key(String key) => find.byKey(ValueKey(key));

/// [words] in the line [key].
Finder _in(String key, String words) => find.descendant(of: _key(key), matching: find.textContaining(words));

/// The panel over the privacy page, answered with [answer], in [language] at [size], the text [scale] times as large.
Future<void> _open(
  WidgetTester tester,
  Map<String, dynamic> answer, {
  Size size = const Size(800, 2400),
  String language = 'en',
  double scale = 1,
  bool assistants = true,
}) async {
  tester.platformDispatcher
    ..localesTestValue = [Locale(language)]
    ..localeTestValue = Locale(language)
    ..textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final space = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {
      WorkspaceFeature.priceNegotiations.dbKey: true,
      WorkspaceFeature.dataAccessLog.dbKey: false,
      WorkspaceFeature.mcpAccess.dbKey: assistants,
    },
  );
  space.memberNames.addAll({'m-ada': 'Ada Owner', 'm-carl': 'Carl Clerk', 'm-pia': 'Pia Practitioner'});
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(
          workspace: space,
          calendar: FakeCalendarRepository()..accessMap = AccessMap.fromJson(answer),
          floorPlan: FakeFloorPlanRepository()..seedSmallPlan(),
        ),
        // a second business of the person, one with assistants
        enabledFeaturesOfProvider(_other.id).overrideWith((ref) async => {WorkspaceFeature.mcpAccess}),
        memberNamesOfProvider(_other.id).overrideWith((ref) async => {'m-ada': 'Ada Owner'}),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go('/privacy');
  await tester.pumpAndSettle();
  await tester.ensureVisible(_key('privacy-who-can-see'));
  await tester.pumpAndSettle();
  await tester.tap(_key('privacy-who-can-see'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('each line names the people of the answer', (tester) async {
    await _open(tester, _whole);
    expect(_in('access-rule-finances', 'Besides you: Ada Owner, 1 other person.'), findsOneWidget);
    expect(_in('access-rule-outside', 'Olga OUTSIDE, 1 other person'), findsOneWidget);
    expect(_in('access-rule-personal', 'Besides you: Ada Owner, Carl Clerk.'), findsOneWidget);
    expect(_in('access-rule-pay', 'Only you.'), findsOneWidget, reason: 'the line applies, and nobody is on it');
    expect(_in('access-rule-client-records', 'Besides you: Pia Practitioner.'), findsOneWidget);
    expect(_in('access-rule-client-records', 'A later appointment can add somebody.'), findsOneWidget);
    expect(_in('access-rule-negotiations', 'Besides you: Ada Owner.'), findsOneWidget);
  });

  testWidgets('no line speaks of a right', (tester) async {
    await _open(tester, _whole);
    final texts = find.descendant(of: _key('access-sheet'), matching: find.byType(Text));
    final words = [for (final text in tester.widgetList<Text>(texts)) text.data ?? ''].join(' ');
    expect(words, isNot(matches(RegExp('permission|finance admin|viewFinances', caseSensitive: false))));
  });

  testWidgets('a line that does not apply is not there', (tester) async {
    const absent = {'pay', 'client_records', 'billing_documents'};
    await _open(tester, {..._whole}..removeWhere((key, _) => absent.contains(key)));
    expect(_key('access-rule-personal'), findsOneWidget);
    for (final key in _newer.where((key) => key != 'access-rule-personal')) {
      expect(_key(key), findsNothing);
    }
  });

  testWidgets('an answer without the newer lines shows the ones it has', (tester) async {
    await _open(tester, {for (final key in _known) key: _whole[key]});
    expect(_in('access-rule-finances', 'Ada Owner'), findsOneWidget);
    expect(_key('access-rule-negotiations'), findsOneWidget);
    for (final key in _newer) {
      expect(_key(key), findsNothing, reason: 'nobody said that nobody reads it');
    }
  });

  testWidgets('one line leads to the assistants', (tester) async {
    await _open(tester, _whole);
    await tester.ensureVisible(_key('access-assistants'));
    await tester.tap(_key('access-assistants'));
    await tester.pumpAndSettle();
    expect(_key('access-sheet'), findsNothing);
    expect(GoRouter.of(tester.element(find.byType(Scaffold).first)).state.uri.path, '/assistants');
  });

  testWidgets('without assistants in the business there is no line to them', (tester) async {
    await _open(tester, _whole, assistants: false);
    expect(_key('access-rule-finances'), findsOneWidget);
    expect(_key('access-assistants'), findsNothing);
  });

  for (final open in const [true, false]) {
    testWidgets('asked about another business, the line is there ${open ? 'when' : 'only when'} the open one has assistants', (tester) async {
      await _open(tester, _whole, assistants: open);
      final panel = tester.element(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_AccessSheet'));
      Navigator.of(panel).pop();
      await tester.pumpAndSettle();
      final page = tester.element(find.byType(PrivacyScreen));
      unawaited(showAccessSheet(page, page as WidgetRef, business: _other));
      await tester.pumpAndSettle();
      expect(find.textContaining('Other House'), findsWidgets);
      expect(_in('access-rule-finances', 'Ada Owner'), findsOneWidget);
      expect(_key('access-assistants'), open ? findsOneWidget : findsNothing);
    });
  }

  for (final width in const [390.0, 1440.0]) {
    testWidgets('in German with text twice as large every line has room at ${width.toInt()} wide', (tester) async {
      await _open(tester, _whole, size: Size(width, 900), language: 'de', scale: 2);
      for (final key in ['access-rule-finances', ..._newer, 'access-assistants']) {
        await tester.scrollUntilVisible(
          _key(key),
          200,
          scrollable: find.descendant(of: _key('access-sheet'), matching: find.byType(Scrollable)).first,
        );
        final box = tester.getRect(_key(key));
        expect(box.left, greaterThanOrEqualTo(0), reason: key);
        expect(box.right, lessThanOrEqualTo(width), reason: key);
      }
      expect(_in('access-assistants', 'Assistenten und verbundene Apps'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
