// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timer on the page Time: Start, Stop, Finish and Save leave one time and no draft, whatever happens on the way: a lost
// answer, the app closed, a refusal, no connection, a device that cannot keep it.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/storage/device_store.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/projects/data/time_draft_store.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/projects/domain/time_draft.dart';
import 'package:deskilo/features/projects/presentation/member_time_form.dart';
import 'package:deskilo/features/projects/presentation/member_time_screen.dart';
import 'package:deskilo/features/projects/presentation/member_timer_changes.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show projectCommandProvider;
import 'package:deskilo/features/projects/providers/time_draft_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/offline_store_faults.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// A clock the test moves.
class _Clock implements Clock {
  DateTime at = DateTime.utc(2026, 12, 28, 9);

  @override
  DateTime now() => at;
}

/// What becomes of the next time that is sent.
enum _Next { takes, takesAndIsLost, isLost, refuses }

/// The server: it keeps what is added, once under one id, and refuses the same id with other values as the real one does.
class _Server {
  final entries = <Map<String, Object?>>[];
  final adds = <String>[];
  bool offline = false;
  _Next next = _Next.takes;
  static const _refusal = Refusal(code: DkCode.dkn01, message: 'no', details: '{"reason": "team"}');
  List<Object?> projects = [_project('p-1', 'Extension of the workshop')];
  List<Object?> tasks = [];

  /// Answers one request of the page.
  Future<Map<String, Object?>> call(String workspace, String op, Map<String, Object?> data) async {
    if (offline) throw Exception('SocketException: Connection reset by peer');
    switch (op) {
      case 'mine':
        return {
          'projects': projects,
          'entries': [...entries],
          'events': tasks,
        };
      case 'add':
        adds.add('${data['id']}');
        if (next == _Next.isLost) throw Exception('SocketException: Connection reset by peer');
        if (next == _Next.refuses) throw _refusal;
        final before = entries.where((e) => e['id'] == data['id']).firstOrNull;
        final row = {
          for (final k in ['id', 'project', 'day', 'at_time', 'minutes', 'label']) k: data[k],
          'state': 'awaiting',
          'reason': null,
        };
        if (before != null && jsonEncode(before) != jsonEncode(row)) {
          throw const Refusal(code: DkCode.dkg30, message: 'other values under this id');
        }
        if (before == null) entries.add(row);
        if (next == _Next.takesAndIsLost) throw Exception('SocketException: Connection reset by peer');
        return const {};
    }
    fail('the page asked for $op');
  }
}

/// A project of the member.
Map<String, Object?> _project(String id, String title, {String? closedOn}) => {
  'id': id,
  'title': title,
  'starts': '2026-01-01',
  'ends': null,
  'closed_on': closedOn,
};

void main() {
  late _Server server;
  late _Clock clock;
  late DeviceStore device;
  setUp(() {
    server = _Server();
    clock = _Clock();
    device = MemoryDeviceStore();
  });

  /// Lets what runs come to rest.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
  }

  /// Opens the page as the app does when it is started.
  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(1000, 1800),
    double text = 1,
    String locale = 'en',
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          ...standardTestOverrides(clock: clock),
          projectCommandProvider.overrideWithValue(server.call),
          timeDraftStoreProvider.overrideWith((ref, workspace) => device),
        ],
        child: MaterialApp(
          locale: Locale(locale),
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
    await settle(tester);
  }

  /// Taps [name] and lets the page answer.
  Future<void> tap(WidgetTester tester, String name) async {
    await tester.ensureVisible(_k(name));
    await tester.tap(_k(name));
    await settle(tester);
  }

  /// What the device holds.
  Future<TimeDrafts> held() async => switch (await device.read()) {
    null => const TimeDrafts(),
    final text => timeDraftsFromText(text),
  };

  /// Starts, works for [minutes] and stops; the id of the draft.
  Future<String> work(WidgetTester tester, int minutes) async {
    await tap(tester, 'member-timer-start');
    clock.at = clock.at.add(Duration(minutes: minutes));
    await tap(tester, 'member-timer-stop');
    return (await held()).unsaved.first.id;
  }

  /// Opens the form on the draft [id], says what was done and saves.
  Future<void> finish(WidgetTester tester, String id, {String words = 'Drew the plan'}) async {
    await tap(tester, 'member-timer-finish-$id');
    await tester.enterText(_k('member-time-label'), words);
    await tap(tester, 'member-time-save');
  }

  testWidgets('Stop, Finish and Save leave one time and no draft', (tester) async {
    await open(tester);
    final id = await work(tester, 45);
    expect(find.text('Not saved yet'), findsOneWidget);
    expect(find.textContaining('45 min'), findsOneWidget);
    await finish(tester, id);
    expect(server.adds, [id]);
    expect(server.entries.single, containsPair('minutes', 45));
    expect(server.entries.single, containsPair('at_time', '2026-12-28T09:00:00.000Z'));
    expect((await held()).unsaved, isEmpty);
    expect(_k('member-timer-draft-$id'), findsNothing);
    expect(_k('member-time-$id'), findsOneWidget);
  });

  testWidgets('without a project it is not saved, and the form says so at the field', (tester) async {
    server.projects = [_project('p-1', 'Extension'), _project('p-2', 'Open house')];
    await open(tester);
    final id = await work(tester, 30);
    await finish(tester, id);
    expect(server.adds, isEmpty);
    expect(find.text(lookupAppLocalizations(const Locale('en')).projectsChooseProject), findsOneWidget);
    expect((await held()).unsaved.single.id, id);
  });

  testWidgets('project and words said while it runs stand in the form', (tester) async {
    server.projects = [_project('p-1', 'Extension'), _project('p-2', 'Open house')];
    await open(tester);
    await tap(tester, 'member-timer-start');
    await tap(tester, 'member-timer-describe');
    await tap(tester, 'member-time-project');
    await tester.tap(find.text('Open house').last);
    await settle(tester);
    await tester.enterText(_k('member-time-label'), 'Hung the signs');
    await tap(tester, 'member-timer-described');
    expect(((await held()).running!.project, (await held()).running!.label), ('p-2', 'Hung the signs'));
    clock.at = clock.at.add(const Duration(minutes: 20));
    await tap(tester, 'member-timer-stop');
    final id = (await held()).unsaved.single.id;
    await tap(tester, 'member-timer-finish-$id');
    // whoever forgot to stop writes the right length
    await tester.enterText(_k('member-time-minutes'), '15 min');
    await tap(tester, 'member-time-save');
    expect(server.entries.single, allOf(containsPair('project', 'p-2'), containsPair('minutes', 15)));
  });

  testWidgets('a lost answer keeps the draft; the app is started again and there is one time', (tester) async {
    await open(tester);
    final id = await work(tester, 45);
    server.next = _Next.takesAndIsLost;
    await finish(tester, id);
    expect(find.textContaining('No answer came'), findsWidgets);
    expect((await held()).unsaved.single.id, id);
    server.next = _Next.takes;
    await open(tester);
    expect(server.entries, hasLength(1));
    expect(_k('member-timer-draft-$id'), findsNothing);
    expect((await held()).unsaved, isEmpty);
  });

  testWidgets('a request that never arrived: after a new start the same id is sent, and there is one time', (
    tester,
  ) async {
    await open(tester);
    final id = await work(tester, 45);
    server.next = _Next.isLost;
    await finish(tester, id);
    server.next = _Next.takes;
    await open(tester);
    expect(_k('member-timer-draft-$id'), findsOneWidget);
    await finish(tester, id, words: 'Drew the whole plan');
    expect(server.adds.toSet(), {id});
    expect(server.entries.single, containsPair('label', 'Drew the whole plan'));
    expect((await held()).unsaved, isEmpty);
  });

  testWidgets('a refusal keeps the draft with the words of the server, in the form and on the draft', (tester) async {
    await open(tester);
    final id = await work(tester, 45);
    server.next = _Next.refuses;
    await finish(tester, id);
    expect(find.textContaining('You cannot record time on this project any more'), findsWidgets);
    await open(tester);
    expect(
      find.descendant(
        of: _k('member-timer-draft-$id'),
        matching: find.textContaining('You cannot record time on this project any more'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('Discard asks once and takes the draft out', (tester) async {
    await open(tester);
    final id = await work(tester, 5);
    await tap(tester, 'member-timer-discard-$id');
    expect((await held()).unsaved, hasLength(1));
    await tap(tester, 'member-timer-discard-confirm');
    expect((await held()).unsaved, isEmpty);
    expect(_k('member-timer-draft-$id'), findsNothing);
  });

  testWidgets('Cancel keeps what was asked about', (tester) async {
    await open(tester);
    final answer = askAboutTimer(
      tester.element(find.byType(MemberTimeScreen)),
      title: 'Discard?',
      why: 'It is gone then.',
      yes: 'Discard',
      name: 'yes',
    );
    await settle(tester);
    await tap(tester, 'member-timer-keep');
    expect(await answer, isFalse);
  });

  testWidgets('without the projects the words of the timer can be said all the same, and its project stays', (
    tester,
  ) async {
    final running = const TimeDrafts().start('a', clock.at, project: 'p-1');
    device = MemoryDeviceStore(timeDraftsToText(running));
    await open(tester);
    unawaited(
      openTimerWords(
        tester.element(find.byType(MemberTimeScreen)),
        workspaceId: 'ws-1',
        book: const MemberTimeBook(),
        draft: running.running!,
      ),
    );
    await settle(tester);
    expect(_k('member-time-project'), findsNothing);
    await tester.enterText(_k('member-time-label'), 'Hung the signs');
    await tap(tester, 'member-timer-described');
    expect(((await held()).running!.project, (await held()).running!.label), ('p-1', 'Hung the signs'));
  });

  testWidgets('Continue on a time and on an event starts a new draft; not where the project is closed', (tester) async {
    Map<String, Object?> row(String id, String project, String label) => {
      'id': id, 'project': project, 'day': '2026-12-01', 'at_time': null, 'minutes': 60, 'label': label, //
    };
    server.projects = [_project('p-1', 'Extension'), _project('p-2', 'Old house', closedOn: '2026-12-02')];
    server.entries.addAll([
      {...row('t-1', 'p-1', 'Drew the plan'), 'state': 'posted', 'reason': null},
      {...row('t-2', 'p-2', 'Swept'), 'state': 'posted', 'reason': null},
    ]);
    server.tasks = [
      {...row('e-1', 'p-1', 'Next visit'), 'done_on': null},
      {...row('e-2', 'p-2', 'Last visit'), 'done_on': null},
    ];
    await open(tester);
    expect(_k('member-time-continue-t-2'), findsNothing);
    expect(_k('member-task-continue-e-2'), findsNothing);
    await tap(tester, 'member-time-continue-t-1');
    final first = (await held()).running!;
    expect((first.project, first.label), ('p-1', 'Drew the plan'));
    expect(first.id, isNot('t-1'));
    clock.at = clock.at.add(const Duration(minutes: 10));
    await tap(tester, 'member-task-continue-e-1');
    final now = await held();
    expect((now.running!.project, now.running!.label), ('p-1', 'Next visit'));
    expect((now.unsaved.single.id, now.unsaved.single.minutes), (first.id, 10));
  });

  testWidgets('without a connection Start, Stop and Discard work, and Finish waits for it', (tester) async {
    server.offline = true;
    await open(tester);
    final id = await work(tester, 45);
    expect(tester.widget<TextButton>(_k('member-timer-finish-$id')).onPressed, isNull);
    expect(find.textContaining('needs the connection'), findsOneWidget);
    server.offline = false;
    await tap(tester, 'member-time-retry');
    expect(find.textContaining('needs the connection'), findsNothing);
    await finish(tester, id);
    expect(server.entries, hasLength(1));

    server.offline = true;
    await open(tester);
    final other = await work(tester, 5);
    await tap(tester, 'member-timer-discard-$other');
    await tap(tester, 'member-timer-discard-confirm');
    expect((await held()).unsaved, isEmpty);
  });

  testWidgets('without a project that takes time there is no Start; a draft that is there can still go', (
    tester,
  ) async {
    server.projects = [_project('p-1', 'Extension', closedOn: '2026-12-02')];
    device = MemoryDeviceStore(timeDraftsToText(const TimeDrafts().start('a', clock.at).stop(clock.at)));
    await open(tester);
    expect(_k('member-timer-start'), findsNothing);
    expect(_k('member-time-add'), findsNothing);
    expect(_k('member-timer-finish-a'), findsNothing);
    expect(_k('member-timer-discard-a'), findsOneWidget);
  });

  testWidgets('a device that cannot keep it says so, and nothing seems to run', (tester) async {
    final faulty = FaultyOfflineStore();
    device = faulty;
    await open(tester);
    faulty.writeFaults.add(OfflineWriteFault.beforeCommit);
    await tap(tester, 'member-timer-start');
    expect(find.textContaining('could not keep the timer'), findsOneWidget);
    expect(_k('member-timer-running'), findsNothing);
    expect(_k('member-timer-start'), findsOneWidget);
  });

  testWidgets('what cannot be read is said, and begun again only after a question', (tester) async {
    device = MemoryDeviceStore('not ours');
    await open(tester);
    expect(_k('member-timer-start'), findsNothing);
    await tap(tester, 'member-timer-again');
    expect(await device.read(), 'not ours');
    await tap(tester, 'member-timer-again-confirm');
    expect((await held()).unsaved, isEmpty);
    expect(_k('member-timer-start'), findsOneWidget);
  });

  testWidgets('another window started one meanwhile: Start shows it and starts none', (tester) async {
    await open(tester);
    await device.write(timeDraftsToText(const TimeDrafts().start('b', clock.at, label: 'Theirs')));
    await tap(tester, 'member-timer-start');
    expect(find.textContaining('another window'), findsOneWidget);
    expect(find.text('Theirs'), findsOneWidget);
    expect((await held()).unsaved, isEmpty);
  });

  testWidgets('a clock that was set back asks for the length', (tester) async {
    await open(tester);
    final id = await work(tester, -60);
    await tap(tester, 'member-timer-finish-$id');
    expect(
      tester
          .widget<TextField>(find.descendant(of: _k('member-time-minutes'), matching: find.byType(TextField)))
          .controller!
          .text,
      '',
    );
    expect(find.textContaining('clock of this device was set back'), findsOneWidget);
  });

  testWidgets('the running time goes on every second and is said to a screen reader once', (tester) async {
    final semantics = tester.ensureSemantics();
    device = MemoryDeviceStore(timeDraftsToText(const TimeDrafts().start('a', clock.at)));
    clock.at = clock.at.add(const Duration(minutes: 5));
    await open(tester);
    expect(find.text('0:05:00'), findsOneWidget);
    final said = tester.getSemantics(_k('member-timer-elapsed')).label;
    expect(said, contains('5 min'));
    clock.at = clock.at.add(const Duration(minutes: 3, seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:08:02'), findsOneWidget);
    final node = tester.getSemantics(_k('member-timer-elapsed'));
    expect(node.label, said);
    expect(node.flagsCollection.isLiveRegion, isFalse);

    // nothing is drawn while the app is not in front
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    clock.at = clock.at.add(const Duration(minutes: 1));
    await tester.pump(const Duration(seconds: 2));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('0:09:02'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('on a phone the cards of the timer are as wide as those under My time', (tester) async {
    server.entries.add({
      'id': 't-1', 'project': 'p-1', 'day': '2026-12-01', 'at_time': null, 'minutes': 60, 'label': 'Drew the plan', //
      'state': 'posted', 'reason': null,
    });
    // a letter of the test font is twice as wide as a real one: at full size its lines fill every card
    await open(tester, size: const Size(390, 1800), text: 0.5);
    final id = await work(tester, 45);
    await tap(tester, 'member-timer-start');
    final time = tester.getRect(_k('member-time-t-1'));
    for (final card in ['member-timer-draft-$id', 'member-timer-running']) {
      final rect = tester.getRect(_k(card));
      expect((rect.left, rect.width), (time.left, time.width), reason: card);
    }
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('it stands $width wide with larger text, in English and in German', (tester) async {
      await tester.runAsync(() => AppLocalizations.delegate.load(const Locale('de')));
      device = MemoryDeviceStore(
        timeDraftsToText(
          const TimeDrafts()
              .start('a', DateTime.utc(2026, 12, 27, 8), project: 'p-1', label: 'Measured the rooms and drew the plan')
              .start(
                'b',
                DateTime.utc(2026, 12, 27, 12),
                project: 'p-1',
                label: 'Wrote to the carpenter about the doors',
              )
              .refused('a', 'You cannot record time on this project any more. Ask the person who looks after it.'),
        ),
      );
      for (final locale in ['en', 'de']) {
        await open(tester, size: Size(width, 1800), text: 1.3, locale: locale);
        expect(tester.takeException(), isNull);
        expect(_k('member-timer-running'), findsOneWidget);
        expect(_k('member-timer-draft-a'), findsOneWidget);
      }
    });
  }
}
