// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner says in the setup guide what the business does first: the list of
// goals, the write, what a refusal leaves, and what follows once the goal has
// happened. The kind of the business only suggests.
import 'dart:async';

import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_launch_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_goal_question.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_guide_list.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_resume_banner.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The server of a freelancer: the invoice is suggested, the quote and time
/// are the other two goals.
class _Server extends FakeLocalSetupRepository {
  /// The stored choice, as the setting holds it: a code, 'none', or nothing.
  String choice = '';

  /// The goals that have happened.
  final Set<String> happened = {};

  /// Whether the server sends the keys of the choice at all.
  bool older = false;

  /// What a choice is refused with; null while it is taken.
  Exception? refusal;

  /// Held back until a test completes it; null answers at once.
  Completer<void>? held;

  static const _goals = ['invoice', 'quote', 'time'];
  static const _steps = {
    'invoice': ['legal_identity', 'payment_methods'],
    'quote': ['legal_identity'],
    'time': <String>[],
  };

  @override
  Future<SetupStatus> setupStatus(String workspaceId) async {
    statusReads++;
    final goal = choice == 'none' ? null : (choice.isEmpty ? 'invoice' : choice);
    return SetupStatus.fromJson({
      'first_goal': {
        'goal': goal,
        'steps': _steps[goal] ?? const <String>[],
        'reached': happened.contains(goal),
        'can': goal == null || happened.contains(goal) ? null : {'state': 'ready', 'missing': null, 'step': null},
        if (!older) 'choices': _goals,
        if (!older) 'chosen': choice.isNotEmpty,
        if (!older) 'next': happened.contains(goal) ? _goals.where((g) => !happened.contains(g)).firstOrNull : null,
      },
      'steps': [
        for (final id in ['legal_identity', 'payment_methods'])
          {'step': id, 'milestone': 'billing', 'required': false, 'state': 'ready', 'value': 'set', 'route': '/setup/step/$id'},
      ],
      'milestones': [
        {'milestone': 'billing', 'applies': true, 'required': 0, 'ready': 0, 'reached': true},
      ],
    });
  }

  @override
  Future<void> chooseFirstGoal(String workspaceId, SetupGoal? goal) async {
    await held?.future;
    if (refusal case final no?) throw no;
    choice = goal?.code ?? 'none';
  }
}

/// A project of the business that began long ago, unless it [starts] later or was closed.
Project _project(String id, {String starts = '2020-01-01', String? closedOn}) =>
    Project(id: id, title: id, category: 'Web', customer: 'c1', starts: starts, closedOn: closedOn);

/// Finds by the value of a key.
Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the guide, or another [home], over [server], on a window [width] wide.
Future<void> _open(
  WidgetTester tester,
  _Server server, {
  double width = 390,
  double scale = 1,
  String locale = 'en',
  List<Project> projects = const [],
  Widget home = const Scaffold(body: SetupGuideList()),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1400);
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => home),
      for (final page in ['quotes/new/edit', 'projects', 'projects/:id'])
        GoRoute(
          path: '/money/$page',
          builder: (_, state) => Scaffold(appBar: AppBar(), body: Text('page ${state.uri}')),
        ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(localSetup: server),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.setupGuide,
          WorkspaceFeature.invoicing,
          WorkspaceFeature.customerQuotes,
          WorkspaceFeature.projectTime,
        }),
        projectListProvider.overrideWith((ref, _) async => ProjectBook(projects: projects)),
        myPermissionsProvider.overrideWithValue(const {WorkspacePermission.manageConfiguration}),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Presses the control with the key [key] and waits until its page or its sheet stands.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Opens the list of goals and takes [goal] in it.
Future<void> _choose(WidgetTester tester, String goal) async {
  await _press(tester, 'setup-goal-change');
  await _press(tester, 'setup-goal-choice-$goal');
  await _press(tester, 'setup-goal-take');
}

/// Waits until the message of a refusal has left the page.
Future<void> _messageGone(WidgetTester tester) => tester.pumpAndSettle(const Duration(seconds: 10));

/// Has the open page read the guide again, as after a change made elsewhere.
Future<void> _readAgain(WidgetTester tester) async {
  readSetupAgain(ProviderScope.containerOf(tester.element(find.byType(SetupGuideList))), 'ws-1');
  await tester.pumpAndSettle();
}

/// The banner of the overview, which leads back to the guide.
final _bannerPage = Consumer(
  builder: (_, ref, _) => Scaffold(body: Column(children: [?setupResumeBannerFor(ref, 'ws-1', configures: true)])),
);

/// The words of the heading over the goal's steps.
String _heading(WidgetTester tester) => tester.widget<Text>(_key('setup-goal-title')).data!;

void main() {
  testWidgets('a freelancer who chooses the quote is led to the quote', (tester) async {
    final server = _Server();
    await _open(tester, server);
    expect(find.text('What do you want to do first?'), findsOneWidget);
    expect(_heading(tester), 'Send your first invoice');
    await _choose(tester, 'quote');
    expect(server.choice, 'quote');
    expect(_heading(tester), 'Send your first quote');
    expect(find.text('You can send your first quote.'), findsOneWidget);
    await _press(tester, 'setup-guide-ready-act');
    expect(find.text('page /money/quotes/new/edit'), findsOneWidget);
  });

  testWidgets('a goal has one name: the question and the heading under it say the same', (tester) async {
    for (final goal in ['class_booking', 'appointment', 'place_booking']) {
      await _open(tester, _Server()..choice = goal);
      expect(_heading(tester), tester.widget<Text>(_key('setup-goal-now')).data, reason: goal);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the usual goal of the kind is marked, and the list opens on the one that counts', (tester) async {
    final server = _Server()..choice = 'quote';
    await _open(tester, server);
    await _press(tester, 'setup-goal-change');
    expect(
      find.descendant(of: _key('setup-goal-choice-quote'), matching: find.text('Send your first quote')),
      findsOneWidget,
    );
    expect(tester.widget<RadioGroup<SetupGoal>>(find.byType(RadioGroup<SetupGoal>)).groupValue, SetupGoal.quote);
  });

  testWidgets('a refusal keeps the goal that counted and says why', (tester) async {
    final server = _Server()..refusal = const SetupGoalOff();
    await _open(tester, server);
    await _choose(tester, 'quote');
    expect(find.text('This function is off by now, so nothing has changed. Choose something else.'), findsOneWidget);
    expect(_heading(tester), 'Send your first invoice');
    server.refusal = Exception('the server fell over');
    await _messageGone(tester);
    await _choose(tester, 'quote');
    expect(find.text('Your choice was not saved. What counted before still counts.'), findsOneWidget);
    expect(_heading(tester), 'Send your first invoice');
    // and once the server takes it, the same way leads there
    server.refusal = null;
    await _messageGone(tester);
    await _choose(tester, 'quote');
    expect(_heading(tester), 'Send your first quote');
  });

  testWidgets('nothing is pressed twice while the choice is on its way', (tester) async {
    final server = _Server()..held = Completer<void>();
    await _open(tester, server, width: 800);
    await _choose(tester, 'time');
    expect(tester.widget<TextButton>(_key('setup-goal-change')).onPressed, isNull);
    expect(tester.widget<FilledButton>(_key('setup-goal-take')).onPressed, isNull);
    server.held!.complete();
    await tester.pumpAndSettle();
    expect(_heading(tester), 'Record your first time');
    expect(_key('setup-goal-take'), findsNothing);
  });

  testWidgets('a server from before the choice asks nothing', (tester) async {
    await _open(tester, _Server()..older = true);
    expect(_heading(tester), 'Send your first invoice');
    expect(find.text('What do you want to do first?'), findsNothing);
  });

  testWidgets('a goal without steps shows no counter, and with several projects its button leads to their list', (tester) async {
    await _open(tester, _Server()..choice = 'time', projects: [_project('p1'), _project('p2')]);
    expect(_heading(tester), 'Record your first time');
    expect(_key('setup-goal-count'), findsNothing);
    await _press(tester, 'setup-guide-ready-act');
    expect(find.text('page /money/projects'), findsOneWidget);
  });

  testWidgets('with one project open its button leads to where time is recorded', (tester) async {
    await _open(
      tester,
      _Server()..choice = 'time',
      projects: [_project('p1'), _project('later', starts: '2999-01-01'), _project('over', closedOn: '2020-02-01')],
    );
    expect(find.widgetWithText(FilledButton, 'Record time'), findsOneWidget);
    await _press(tester, 'setup-guide-ready-act');
    expect(find.text('page /money/projects/p1?part=work'), findsOneWidget);
  });

  testWidgets('back from the button of the goal the guide is read again', (tester) async {
    final server = _Server()..choice = 'quote';
    await _open(tester, server);
    final before = server.statusReads;
    await _press(tester, 'setup-guide-ready-act');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(server.statusReads, before + 1);
  });

  testWidgets('no goal any more: the guide names none, and another one can still be chosen', (tester) async {
    final server = _Server()..choice = 'none';
    await _open(tester, server);
    expect(_key('setup-goal-title'), findsNothing);
    expect(find.text('No goal any more'), findsOneWidget);
    await _choose(tester, 'invoice');
    expect(_heading(tester), 'Send your first invoice');
  });

  testWidgets('the chosen goal has happened: it says so and leads to the next one', (tester) async {
    final server = _Server()
      ..choice = 'quote'
      ..happened.add('quote');
    await _open(tester, server);
    expect(find.text('Your first quote is sent.'), findsOneWidget);
    expect(find.text('Next: Send your first invoice'), findsOneWidget);
    await _press(tester, 'setup-goal-next');
    expect(server.choice, 'invoice');
    expect(_heading(tester), 'Send your first invoice');
    expect(_key('setup-goal-happened'), findsNothing);
  });

  testWidgets('nothing more: the guide names no goal, and the banner is gone', (tester) async {
    final server = _Server()
      ..choice = 'quote'
      ..happened.add('quote');
    await _open(tester, server);
    server.refusal = Exception('the server fell over');
    await _press(tester, 'setup-goal-nothing-more');
    expect(find.text('Your choice was not saved. What counted before still counts.'), findsOneWidget);
    expect(_key('setup-goal-happened'), findsOneWidget);
    server.refusal = null;
    await _messageGone(tester);
    await _press(tester, 'setup-goal-nothing-more');
    expect(server.choice, 'none');
    expect(_key('setup-goal-happened'), findsNothing);
    expect(find.text('No goal any more'), findsOneWidget);
    await _open(tester, server, home: _bannerPage);
    expect(_key('setup-resume-banner'), findsNothing);
  });

  testWidgets('every goal has happened: there is no next one to offer', (tester) async {
    await _open(
      tester,
      _Server()
        ..choice = 'time'
        ..happened.addAll(['invoice', 'quote', 'time']),
    );
    expect(find.text('Your first time is recorded.'), findsOneWidget);
    expect(_key('setup-goal-next'), findsNothing);
    expect(_key('setup-goal-nothing-more'), findsOneWidget);
  });

  testWidgets('the suggested goal is spoken of only when it happens while the page is open', (tester) async {
    final server = _Server();
    await _open(tester, server);
    server.happened.add('invoice');
    await _readAgain(tester);
    expect(find.text('Your first invoice is written.'), findsOneWidget);
    expect(find.text('Next: Send your first quote'), findsOneWidget);
    // who comes later, never having chosen, sees the guide as before
    await tester.pumpWidget(const SizedBox());
    await _open(tester, server);
    expect(_key('setup-goal-happened'), findsNothing);
    expect(find.text('What do you want to do first?'), findsNothing);
  });

  testWidgets('a server from before the choice offers no next goal', (tester) async {
    final server = _Server()..older = true;
    await _open(tester, server);
    server.happened.add('invoice');
    await _readAgain(tester);
    expect(_key('setup-goal-happened'), findsNothing);
  });

  testWidgets('the app closed and opened again: the quote is still the goal, in the guide and on its banner', (tester) async {
    final server = _Server();
    await _open(tester, server);
    await _choose(tester, 'quote');
    await tester.pumpWidget(const SizedBox());
    await _open(tester, server);
    expect(_heading(tester), 'Send your first quote');
    await tester.pumpWidget(const SizedBox());
    await _open(tester, server, home: _bannerPage);
    expect(find.text('Send your first quote'), findsOneWidget);
    expect(find.text('You can send your first quote.'), findsOneWidget);
  });

  testWidgets('the check before going live speaks of the chosen goal', (tester) async {
    await _open(tester, _Server()..choice = 'quote', home: const SetupLaunchScreen());
    expect(find.textContaining('You can send your first quote.'), findsOneWidget);
  });

  testWidgets('German in large text on a phone: what has happened and what comes next have room', (tester) async {
    await _open(
      tester,
      _Server()
        ..choice = 'quote'
        ..happened.addAll(['invoice', 'quote']),
      scale: 1.3,
      locale: 'de',
    );
    expect(find.text('Ihr erstes Angebot ist verschickt.'), findsOneWidget);
    expect(find.text('Als Nächstes: Erfassen Sie Ihre erste Arbeitszeit'), findsOneWidget);
    expect(find.text('Nichts weiter'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final (width, sheet) in [(390.0, true), (768.0, false), (1440.0, false)]) {
    testWidgets('German in large text at ${width.toInt()} px: ${sheet ? 'a sheet' : 'rows in the card'}', (tester) async {
      await _open(tester, _Server(), width: width, scale: 1.3, locale: 'de');
      expect(_key('setup-goal-take'), findsNothing);
      await _press(tester, 'setup-goal-change');
      expect(find.byType(SetupGoalSheet), sheet ? findsOneWidget : findsNothing);
      expect(find.text('Verschicken Sie Ihr erstes Angebot'), findsOneWidget);
      expect(find.text('Vorgeschlagen'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('by keyboard the arrows only move the choice, and the button takes it', (tester) async {
    final server = _Server();
    await _open(tester, server, width: 800);
    for (final key in [
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.arrowDown,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pumpAndSettle();
    }
    expect(server.choice, isEmpty);
    expect(tester.widget<RadioGroup<SetupGoal>>(find.byType(RadioGroup<SetupGoal>)).groupValue, SetupGoal.time);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(server.choice, 'time');
  });

  testWidgets('a screen reader hears the goal that counts, and the goals as one choice', (tester) async {
    final handle = tester.ensureSemantics();
    await _open(tester, _Server(), width: 800);
    expect(tester.getSemantics(_key('setup-goal-now')), isSemantics(label: 'Send your first invoice', isLiveRegion: true));
    await _press(tester, 'setup-goal-change');
    expect(
      tester.getSemantics(_key('setup-goal-choice-invoice')),
      isSemantics(isInMutuallyExclusiveGroup: true, isChecked: true),
    );
    expect(
      tester.getSemantics(_key('setup-goal-choice-quote')),
      isSemantics(isInMutuallyExclusiveGroup: true, isChecked: false),
    );
    handle.dispose();
  });
}
