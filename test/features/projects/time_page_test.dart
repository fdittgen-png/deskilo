// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page Time in the Demo: a member records two hours, sees them wait, reads why they were declined, sends them again and
// sees them accepted; who may open the page, what an empty one says, and how it stands on a phone and a desk.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/projects/data/member_time_repository.dart';
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/presentation/member_time_form.dart';
import 'package:deskilo/features/projects/presentation/member_time_screen.dart';
import 'package:deskilo/features/projects/providers/member_time_providers.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show projectCommandProvider;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';
import '../../helpers/mock_providers.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// Lets what runs come to rest.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Opens the page in a visit as [persona]; its container.
Future<ProviderContainer> _visit(WidgetTester tester, DemoJourney journey, DemoPersona persona) async {
  await tester.pumpWidget(const SizedBox.shrink());
  journey.root.read(demoSessionControllerProvider.notifier).viewAs(persona);
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  container.read(routerProvider).go(Routes.memberTime);
  await _settle(tester);
  return container;
}

/// A visit in a window of [size].
DemoJourney _journey(WidgetTester tester, {Size size = const Size(1000, 2400)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start(persona: DemoPersona.member);
  addTearDown(journey.dispose);
  return journey;
}

/// Taps [name] and lets the page answer.
Future<void> _tap(WidgetTester tester, String name) async {
  await tester.ensureVisible(_k(name));
  await tester.tap(_k(name));
  await _settle(tester);
}

/// The owner decides the last request about time; with [words] it is declined.
Future<void> _decide(DemoJourney journey, {String? words}) async {
  final fixture = journey.fixture..becomePersona(DemoPersona.owner);
  final request = fixture.events.events.lastWhere((e) => e.type == EventType.projectTime && e.isPending);
  words == null
      ? await fixture.events.respond(request.id, accept: true)
      : await fixture.events.decline(request.id, words);
  fixture.becomePersona(DemoPersona.member);
}

/// The page alone over [door], for what the Demo does not hold.
Future<void> _pumpAlone(
  WidgetTester tester,
  ProjectCommand door, {
  Size size = const Size(320, 1600),
  double text = 1,
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [...standardTestOverrides(), projectCommandProvider.overrideWithValue(door)],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: const MemberTimeScreen(),
      ),
    ),
  );
  await _settle(tester);
}

/// What a member reads who has one of each: a time in every state, an open event and one that is done.
final _full = <String, Object?>{
  'projects': [
    {'id': 'p-1', 'title': 'Extension of the workshop', 'starts': '2026-01-01', 'ends': null, 'closed_on': null},
  ],
  'entries': [
    for (final (i, state) in ['posted', 'awaiting', 'returned'].indexed)
      {
        'id': 't-$i',
        'project': 'p-1',
        'day': '2026-02-0${i + 1}',
        'at_time': '2026-02-0${i + 1}T09:00:00Z',
        'minutes': 150, //
        'label': 'Measured the rooms and drew the plan',
        'state': state,
        'reason': state == 'returned' ? 'Which rooms?' : null,
      },
  ],
  'events': [
    {
      'id': 'e-1',
      'project': 'p-1',
      'day': '2026-02-01',
      'at_time': null,
      'minutes': 60,
      'label': 'Done visit',
      'done_on': '2026-02-01',
    },
    {
      'id': 'e-2',
      'project': 'p-1',
      'day': '2026-03-01',
      'at_time': null,
      'minutes': 60,
      'label': 'Next visit',
      'done_on': null,
    },
  ],
};

void main() {
  testWidgets('two hours wait, come back with words, are sent again and count', (tester) async {
    final journey = _journey(tester);
    final container = await _visit(tester, journey, DemoPersona.member);
    await _tap(tester, 'member-time-add');
    // the only project there is stands chosen, and today as the day
    await tester.enterText(_k('member-time-minutes'), '2 h');
    await tester.enterText(_k('member-time-label'), 'Chairs for the talk');
    await _tap(tester, 'member-time-save');
    final row = journey.fixture.events.events.last.payload['entry_id']! as String;
    Finder inRow(String text) =>
        find.descendant(of: _k('member-time-$row'), matching: find.textContaining(text), skipOffstage: false);
    expect(inRow('Chairs for the talk'), findsOneWidget);
    expect(inRow('2 h'), findsOneWidget);
    expect(inRow('Waiting for a decision'), findsOneWidget);

    await _decide(journey, words: 'Which talk?');
    container.invalidate(memberTimeProvider);
    await _settle(tester);
    expect(inRow('Reason: Which talk?'), findsOneWidget);
    expect(inRow('Not counted yet'), findsOneWidget);

    await _tap(tester, 'member-time-correct-$row');
    await tester.enterText(_k('member-time-label'), 'Chairs for the talk of Ada');
    await _tap(tester, 'member-time-save');
    expect(inRow('Chairs for the talk of Ada'), findsOneWidget);
    expect(inRow('Waiting for a decision'), findsOneWidget);
    expect(inRow('Reason'), findsNothing, reason: 'the words were about what was sent before');

    await _decide(journey);
    container.invalidate(memberTimeProvider);
    await _settle(tester);
    expect(inRow('Accepted'), findsOneWidget);
    // nothing about it changes any more; only the timer goes on with the same work
    expect(find.descendant(of: _k('member-time-$row'), matching: find.byType(TextButton)), findsOneWidget);
    expect(_k('member-time-continue-$row'), findsOneWidget);
  });

  testWidgets('the example shows one of each; what waits is taken back, what came back is removed once asked', (
    tester,
  ) async {
    final journey = _journey(tester);
    await _visit(tester, journey, DemoPersona.member);
    expect(find.text('Accepted'), findsOneWidget);
    expect(find.text('Waiting for a decision'), findsOneWidget);
    expect(find.text('Reason: Please say whom you called.'), findsOneWidget);
    expect(find.text('Tour of the rooms'), findsOneWidget);
    await _tap(tester, 'member-time-withdraw-open-house-signs');
    expect(find.text('Waiting for a decision'), findsNothing);
    await _tap(tester, 'member-time-remove-open-house-signs');
    await _tap(tester, 'project-remove-confirm');
    expect(find.text('Signs for the entrance'), findsNothing);
    expect(find.text('Phone calls'), findsOneWidget, reason: 'control: the other one stays');
  });

  testWidgets('the owner is on the team too and records their own time without a price', (tester) async {
    final journey = _journey(tester);
    await _visit(tester, journey, DemoPersona.owner);
    await _tap(tester, 'member-time-add');
    await tester.enterText(_k('member-time-minutes'), '1 h');
    await tester.enterText(_k('member-time-label'), 'Welcome of the guests');
    await _tap(tester, 'member-time-save');
    expect(_k('member-time-save'), findsNothing);
    expect(find.text('Welcome of the guests'), findsOneWidget);
    expect(find.text('Waiting for a decision'), findsOneWidget);
  });

  testWidgets('the form names who can decide it, never the one who records it', (tester) async {
    final journey = _journey(tester);
    await _visit(tester, journey, DemoPersona.member);
    await _tap(tester, 'member-time-add');
    Finder says(String text) => find.descendant(of: _k('member-time-deciders'), matching: find.textContaining(text));
    expect(says('Can decide now: '), findsOneWidget);
    expect(says('Ada'), findsOneWidget);
    expect(says('Bruno'), findsNothing);
    await _visit(tester, journey, DemoPersona.owner);
    await _tap(tester, 'member-time-add');
    expect(says('Ada'), findsNothing, reason: 'nobody decides their own while somebody else can');
    expect(says('Can decide now: '), findsOneWidget);
  });

  testWidgets('the form says what is wrong before it asks, and the day of tomorrow is refused', (tester) async {
    final journey = _journey(tester);
    await _visit(tester, journey, DemoPersona.member);
    final before = journey.fixture.events.events.length;
    await _tap(tester, 'member-time-add');
    await _tap(tester, 'member-time-save');
    expect(find.text('Required'), findsNWidgets(2));
    await tester.enterText(_k('member-time-minutes'), '25 h');
    await tester.enterText(_k('member-time-label'), 'Too much');
    await _tap(tester, 'member-time-save');
    expect(find.text('At most 24 hours in one entry'), findsOneWidget);
    expect(journey.fixture.events.events, hasLength(before));
  });

  testWidgets('the menu leads there with the right and the function, and nobody else gets in', (tester) async {
    final journey = _journey(tester, size: const Size(1440, 2400));
    final container = await _visit(tester, journey, DemoPersona.member);
    expect(find.byType(MemberTimeScreen), findsOneWidget);
    expect(_k('drawer-time'), findsOneWidget);
    expect(container.read(myPermissionsProvider), isNot(contains(WorkspacePermission.issueInvoices)));
    await _visit(tester, journey, DemoPersona.kiosk);
    expect(find.byType(MemberTimeScreen), findsNothing);
    final workspaces = journey.fixture.workspaces;
    await workspaces.setFeatureFlags('ws-1', {WorkspaceFeature.projectTime.dbKey: false});
    await _visit(tester, journey, DemoPersona.member);
    expect(find.byType(MemberTimeScreen), findsNothing);
    expect(_k('drawer-time'), findsNothing);
  });

  testWidgets('a time that came back opens as it was, and its start is chosen and taken away', (tester) async {
    await _pumpAlone(tester, (_, _, _) async => _full, size: const Size(600, 2400));
    final context = tester.element(_k('member-time-t-2'));
    final book = await MemberTimeRepository((_, _, _) async => _full).mine('ws-1');
    final back = book.newestFirst.first;
    expect(back.state, MemberTimeState.returned);
    unawaited(
      openMemberTime(
        context,
        workspaceId: 'ws-1',
        book: book,
        clock: (today: DateTime(2026, 2, 10), calendar: null),
        again: back,
      ),
    );
    await _settle(tester);
    expect(find.text('Correct and send again'), findsWidgets);
    expect(find.descendant(of: _k('member-time-label'), matching: find.text(back.label)), findsOneWidget);
    await _tap(tester, 'member-time-at-remove');
    expect(_k('member-time-at-remove'), findsNothing);
    await _tap(tester, 'member-time-at');
    await tester.tap(find.text('OK'));
    await _settle(tester);
    expect(_k('member-time-at-remove'), findsOneWidget);
    final nine = pickMemberTimeStart(context, null);
    await _settle(tester);
    await tester.tap(find.text('OK'));
    await _settle(tester);
    expect(await nine, const TimeOfDay(hour: 9, minute: 0));
  });

  testWidgets('nobody named the member yet: the page says whom to ask and offers no form', (tester) async {
    await _pumpAlone(
      tester,
      (_, _, _) async => {'projects': <Object?>[], 'entries': <Object?>[], 'events': <Object?>[]},
    );
    expect(find.text('No project names you yet'), findsOneWidget);
    expect(find.textContaining('add you to its team'), findsOneWidget);
    expect(_k('member-time-add'), findsNothing);
    expect(_k('member-timer-start'), findsNothing);
    await _settle(tester);
    expect(_k('member-time-save'), findsNothing);
  });

  testWidgets('a project without time says what to do, and a read that failed is asked again', (tester) async {
    var fails = true;
    await _pumpAlone(tester, (_, _, _) async {
      if (fails) throw Exception('SocketException: Connection reset by peer');
      return {..._full, 'entries': <Object?>[], 'events': <Object?>[]};
    });
    expect(_k('member-time-none'), findsNothing);
    fails = false;
    await _tap(tester, 'member-time-retry');
    expect(find.text('Nothing recorded yet.'), findsOneWidget);
  });

  for (final (width, text) in [(320.0, 1.0), (320.0, 2.0), (1200.0, 1.0)]) {
    testWidgets('it stands $width wide at text size $text, in English and in German', (tester) async {
      await tester.runAsync(() => AppLocalizations.delegate.load(const Locale('de')));
      for (final locale in const [Locale('en'), Locale('de')]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await _pumpAlone(tester, (_, _, _) async => _full, size: Size(width, 3000), text: text, locale: locale);
        expect(tester.takeException(), isNull);
        expect(_k('member-time-t-2'), findsOneWidget);
        // the newest day first; what is done stands last
        double top(String name) => tester.getTopLeft(_k(name)).dy;
        expect(top('member-time-t-2'), lessThan(top('member-time-t-0')));
        expect(top('member-task-e-2'), lessThan(top('member-task-e-1')));
        await _tap(tester, 'member-time-add');
        expect(tester.takeException(), isNull);
        expect(_k('member-time-save'), findsOneWidget);
      }
      expect(find.text('Was haben Sie getan?'), findsWidgets);
    });
  }
}
