// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup guide, its banner and the check before going live say whether the
// first thing a business wants to do can really be done: yes, the one piece
// that is missing with the way to repair it, or that it could not be checked.
// Never a yes for what nobody knows.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/domain/setup_status.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_launch_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_guide_list.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_resume_banner.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The three places that say it.
enum _Place { guide, banner, launch }

const _ready = {'state': 'ready', 'missing': null, 'step': null};
const _unknown = {'state': 'unknown', 'missing': null, 'step': null};

/// The server's answer that [piece] is missing.
Map<String, Object?> _missing(String piece, [String? step]) => {'state': 'missing', 'missing': piece, 'step': step};

/// A business whose [goal] is ahead, its steps settled but for those in [open];
/// [can] is the server's answer, left out as by an older server when null.
SetupStatus _status({
  Map<String, Object?>? can,
  String goal = 'class_booking',
  List<String> steps = const ['session_services', 'session_timetable'],
  Set<String> open = const {},
}) => SetupStatus.fromJson({
  'first_goal': {'goal': goal, 'steps': steps, 'reached': false, 'can': ?can},
  'steps': [
    for (final id in {...steps, 'session_rooms', 'session_practitioners', 'legal_identity'})
      {
        'step': id,
        'milestone': 'bookable',
        'required': false,
        'state': open.contains(id) ? 'needs_configuration' : 'ready',
        'value': open.contains(id) ? 'missing' : 'set',
        'route': '/setup/step/$id',
      },
  ],
  'milestones': [
    {'milestone': 'bookable', 'applies': true, 'required': 0, 'ready': 0, 'reached': true},
  ],
});

/// A server whose status cannot be read while [down].
class _Server extends FakeLocalSetupRepository {
  _Server({super.status});

  bool down = false;

  @override
  Future<SetupStatus> setupStatus(String workspaceId) {
    if (down) {
      statusReads++;
      return Future.error(StateError('no answer'));
    }
    return super.setupStatus(workspaceId);
  }
}

/// Opens [place] over [server], on a window [width] wide.
Future<void> _open(
  WidgetTester tester,
  _Place place,
  _Server server, {
  double width = 390,
  double scale = 1,
  String locale = 'en',
  Set<WorkspacePermission> rights = const {WorkspacePermission.manageConfiguration},
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1400);
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => switch (place) {
          _Place.guide => const Scaffold(body: SetupGuideList()),
          _Place.launch => const SetupLaunchScreen(),
          _Place.banner => Consumer(
            builder: (_, ref, _) => Scaffold(
              body: Column(children: [?setupResumeBannerFor(ref, 'ws-1', configures: true)]),
            ),
          ),
        },
      ),
      GoRoute(path: '/setup', builder: (_, _) => Scaffold(appBar: AppBar(), body: const Text('the guide'))),
      GoRoute(
        path: '/setup/step/:step',
        builder: (_, state) => Scaffold(appBar: AppBar(), body: Text('step ${state.pathParameters['step']}')),
      ),
      GoRoute(path: '/money/customers', builder: (_, _) => Scaffold(appBar: AppBar(), body: const Text('the customers'))),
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
          WorkspaceFeature.sessions,
          WorkspaceFeature.invoicing,
          WorkspaceFeature.billingCustomers,
        }),
        myPermissionsProvider.overrideWithValue(rights),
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

const _yes = 'You can take your first class booking.';
const _unchecked = 'Could not be checked';

void main() {
  testWidgets('the guide counts no steps as all done while a piece is missing', (tester) async {
    final server = _Server(status: _status(can: _missing('no_room', 'session_rooms')));
    await _open(tester, _Place.guide, server);
    expect(find.byKey(const ValueKey('setup-goal-title')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-goal-count')), findsNothing);
  });

  testWidgets('and counts them while one of them is open', (tester) async {
    final server = _Server(
      status: _status(can: _missing('no_class', 'session_timetable'), open: {'session_timetable'}),
    );
    await _open(tester, _Place.guide, server);
    expect(find.text('1 of 2 done'), findsOneWidget);
  });

  for (final place in _Place.values) {
    group('the ${place.name}', () {
      testWidgets('a read that fails says could not be checked and never ready', (tester) async {
        final server = _Server(status: _status(can: _unknown));
        await _open(tester, place, server);
        expect(find.textContaining(_unchecked), findsOneWidget);
        expect(find.textContaining(_yes), findsNothing);
        expect(find.text('Everything is ready'), findsNothing);

        final before = server.statusReads;
        server.status = _status(can: _ready);
        await tester.tap(find.text('Try again'));
        await tester.pumpAndSettle();
        expect(server.statusReads, before + 1);
        expect(find.textContaining(_yes), findsOneWidget);
        expect(find.textContaining(_unchecked), findsNothing);
      });

      testWidgets('what is missing is named, with one button that opens its step', (tester) async {
        await _open(tester, place, _Server(status: _status(can: _missing('no_room', 'session_rooms'))));
        expect(find.textContaining('A room is missing.'), findsOneWidget);
        expect(find.textContaining(_yes), findsNothing);
        expect(find.text('Everything is ready'), findsNothing);
        final button = find.byKey(
          ValueKey(place == _Place.guide ? 'setup-guide-next-session_rooms' : 'setup-goal-repair'),
        );
        expect(button, findsOneWidget);
        if (place == _Place.guide) {
          expect(
            find.descendant(of: find.byKey(const ValueKey('setup-guide-next')), matching: find.text('Done')),
            findsNothing,
          );
        }
        await tester.tap(button);
        await tester.pumpAndSettle();
        expect(find.text('step session_rooms'), findsOneWidget);
      });

      testWidgets('a state or a piece this app does not know is not a yes', (tester) async {
        for (final can in [
          _missing('no_magic', 'session_rooms'),
          {'state': 'perhaps'},
          <String, Object?>{},
        ]) {
          await _open(tester, place, _Server(status: _status(can: can)));
          expect(find.textContaining(_unchecked), findsOneWidget, reason: '$can');
          expect(find.textContaining(_yes), findsNothing, reason: '$can');
          await tester.pumpWidget(const SizedBox());
        }
      });

      testWidgets('an older server: the page says what it says today', (tester) async {
        await _open(tester, place, _Server(status: _status()));
        expect(find.textContaining(_unchecked), findsNothing);
        expect(find.textContaining(_yes), findsNothing);
        expect(find.textContaining('Everything is ready'), place == _Place.launch ? findsNothing : findsOneWidget);
      });

      testWidgets('no customer yet: the customers\' page for who may add one, else the sentence alone', (tester) async {
        final server = _Server(
          status: _status(goal: 'invoice', steps: ['legal_identity'], can: _missing('no_customer')),
        );
        await _open(tester, place, server);
        expect(find.textContaining('There is no customer yet.'), findsOneWidget);
        expect(find.byKey(const ValueKey('setup-goal-repair')), findsNothing);
        await tester.pumpWidget(const SizedBox());

        await _open(
          tester,
          place,
          server,
          rights: {WorkspacePermission.manageConfiguration, WorkspacePermission.manageBillingCustomers},
        );
        final before = server.statusReads;
        await tester.tap(find.byKey(const ValueKey('setup-goal-repair')));
        await tester.pumpAndSettle();
        expect(find.text('the customers'), findsOneWidget);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(server.statusReads, greaterThan(before), reason: 'back from the customers it is asked again');
      });

      for (final width in [390.0, 768.0, 1440.0]) {
        testWidgets('in German with large text, ${width.toInt()} px wide', (tester) async {
          for (final (can, words) in [
            (_ready, 'Sie können die erste Kursbuchung annehmen.'),
            (_missing('no_room', 'session_rooms'), 'Es fehlt ein Raum.'),
            (_unknown, 'Konnte nicht geprüft werden'),
          ]) {
            await _open(tester, place, _Server(status: _status(can: can)), width: width, scale: 1.3, locale: 'de');
            expect(tester.takeException(), isNull);
            final said = find.textContaining(words);
            expect(said, findsOneWidget);
            expect(tester.getRect(said).right, lessThanOrEqualTo(width));
            await tester.pumpWidget(const SizedBox());
          }
        });
      }
    });
  }

  for (final place in [_Place.guide, _Place.launch]) {
    testWidgets('the ${place.name}: when nothing can be read, nothing is said to be ready', (tester) async {
      final server = _Server(status: _status(can: _ready))..down = true;
      await _open(tester, place, server);
      expect(find.text(_unchecked), findsOneWidget);
      expect(find.textContaining(_yes), findsNothing);
      server.down = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.textContaining(_yes), findsOneWidget);
    });
  }

  testWidgets('before going live a step that has its button already gets no second one', (tester) async {
    final json = _status(can: _missing('no_room', 'session_rooms'), open: {'session_rooms'});
    final required = SetupStatus(
      firstGoal: json.firstGoal,
      milestones: [
        const SetupMilestoneStatus(milestone: 'bookable', applies: true, required: 1, ready: 0, reached: false),
      ],
      steps: [
        for (final s in json.steps)
          SetupStepStatus(
            step: s.step,
            milestone: s.milestone,
            required: s.step == 'session_rooms',
            state: s.state,
            value: s.value,
            route: s.route,
          ),
      ],
    );
    await _open(tester, _Place.launch, _Server(status: required));
    expect(find.text('A room is missing.'), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-launch-fix-session_rooms')), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-goal-repair')), findsNothing);
  });

  testWidgets('steps left to do stay in the guide when the booking can be taken already', (tester) async {
    await _open(tester, _Place.guide, _Server(status: _status(can: _ready, open: {'session_timetable'})));
    expect(find.text(_yes), findsOneWidget);
    expect(find.byKey(const ValueKey('setup-guide-next-session_timetable')), findsOneWidget);
  });
}
