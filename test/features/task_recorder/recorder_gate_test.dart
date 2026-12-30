// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorder is a separate download on the web: whoever never opens it never
// fetches it. This file holds the rule that keeps it out of the first download,
// and shows what a person sees while it is fetched, when that fails, and after,
// and that a device without a recording fetches nothing at the start.
import 'dart:async';
import 'dart:convert';
import 'dart:io' show File;

import 'package:deskilo/core/backend/backend_settings.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/task_recorder/data/recorder_log_backends.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo/features/task_recorder/guide/guide_session.dart';
import 'package:deskilo/features/task_recorder/presentation/recorder_gate.dart';
import 'package:deskilo/features/task_recorder/presentation/screens/task_workbench_screen.dart';
import 'package:deskilo/features/task_recorder/presentation/widgets/recording_indicator.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_alive.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:deskilo/features/task_recorder/providers/recordings_on_device.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import '../../helpers/pump_app.dart';
import 'fixtures/guide_player_app.dart';
import 'fixtures/recording_fixtures.dart';

/// What the app may reach of the recorder before it is fetched, and why.
const _light = {
  'lib/features/task_recorder/presentation/recorder_gate.dart':
      'the one door: it fetches the rest',
  'lib/features/task_recorder/presentation/recorder_addresses.dart':
      'the router and the menus need the addresses',
  'lib/features/task_recorder/providers/recorder_alive.dart':
      'one flag: whether the live layer is needed',
  'lib/features/task_recorder/data/recorder_log.dart':
      'what a storage of recordings can do, for the light question',
  'lib/features/task_recorder/data/recorder_log_backends.dart':
      'the storages, asked at the start whether they hold anything',
  'lib/features/task_recorder/providers/recordings_on_device.dart':
      'the light question whether this device keeps recordings',
  'lib/features/task_recorder/presentation/recorder_page.dart':
      'names the pages that another page opens',
  'lib/features/task_recorder/presentation/recorder_pages.dart':
      'the addresses of those pages, for the router',
  'lib/features/task_recorder/presentation/recorder_target_vocabulary.dart':
      'the contract by which the app hands over the words of an event',
  'packages/deskilo_task_recording/lib/action_catalogue.dart':
      'the features name their own steps with it',
  'packages/deskilo_task_recording/lib/safe_payload.dart':
      'the fields of a named step, part of the catalogue',
  'packages/deskilo_task_recording/lib/step_values.dart':
      'the values a feature reports',
  'packages/deskilo_task_guide_ui/lib/window_observer.dart':
      'the navigator says when a window opens',
};

/// The imports, exports and parts of a file that are loaded with it; those
/// behind `deferred as` are not.
final _directive = RegExp(
  r'''^(?:import|export|part)\s+(?!of\b)([^;]*);''',
  multiLine: true,
);

/// The file `uri` names in `from`, or null for one outside this repository.
String? _fileOf(String from, String uri) {
  for (final (prefix, folder) in const [
    ('package:deskilo/', 'lib/'),
    ('package:deskilo_task_recording/', 'packages/deskilo_task_recording/lib/'),
    ('package:deskilo_task_guide_ui/', 'packages/deskilo_task_guide_ui/lib/'),
  ]) {
    if (uri.startsWith(prefix)) return '$folder${uri.substring(prefix.length)}';
  }
  if (uri.contains(':')) return null;
  return Uri.parse(from).resolve(uri).path;
}

/// Every file reached from `start` with the first download, each with the
/// file that led to it.
Map<String, String?> _firstDownload(String start) {
  final cameFrom = <String, String?>{start: null};
  final open = [start];
  while (open.isNotEmpty) {
    final path = open.removeLast();
    final file = File(path);
    if (!file.existsSync()) continue;
    for (final directive in _directive.allMatches(file.readAsStringSync())) {
      final words = directive.group(1)!;
      if (words.contains(' deferred as ')) continue;
      // Every branch of a conditional import counts: one of them is the web's.
      for (final uri in RegExp("'([^']+)'").allMatches(words)) {
        final next = _fileOf(path, uri.group(1)!);
        if (next == null || cameFrom.containsKey(next)) continue;
        cameFrom[next] = path;
        open.add(next);
      }
    }
  }
  return cameFrom;
}

/// The way from the start of the app to `path`, one file under the other.
String _wayTo(Map<String, String?> cameFrom, String path) {
  final way = <String>[];
  for (String? at = path; at != null; at = cameFrom[at]) {
    way.insert(0, at);
  }
  return way.join('\n    -> ');
}

/// Whether `path` belongs to the recorder or to one of its two packages.
bool _ofRecorder(String path) =>
    path.startsWith('lib/features/task_recorder/') ||
    path.startsWith('packages/deskilo_task_');

/// A library that is not there yet and is fetched by [load].
List<Override> _fetchedBy(Future<void> Function() load) => [
  recorderThereProvider.overrideWithValue(() => false),
  recorderLoaderProvider.overrideWithValue(load),
];

/// Counts its taps, to show whether its state was kept.
class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

/// The number of taps so far.
class _CounterState extends State<_Counter> {
  int _taps = 0;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => setState(() => _taps++),
    child: Text('taps $_taps'),
  );
}

/// Holds who is signed in, which a test may change.
class _Account extends Notifier<String?> {
  @override
  String? build() => 'u1';

  /// Signs [account] in.
  void signIn(String account) => state = account;
}

final _accountProvider = NotifierProvider<_Account, String?>(_Account.new);

void main() {
  test('the first download holds of the recorder only its light files', () {
    final reached = _firstDownload('lib/main.dart');
    expect(reached, contains('lib/app/app.dart'), reason: 'the way is followed');
    final heavy = [
      for (final path in reached.keys)
        if (_ofRecorder(path) && !_light.containsKey(path)) path,
    ]..sort();
    expect(
      heavy,
      isEmpty,
      reason: heavy.map((path) => _wayTo(reached, path)).take(3).join('\n\n'),
    );
    expect(
      _light.keys.where((path) => !reached.containsKey(path)),
      isEmpty,
      reason: 'a file nobody reaches any more leaves the list',
    );
  });

  /// The warnings of the recorder in the trace, the newest first.
  Iterable<String> warnings() => TraceLogger.instance.entries
      .where((e) => e.area == 'recorder')
      .map((e) => e.message);

  group('a page of the recorder', () {
    Future<void> pumpGate(WidgetTester tester, Future<void> Function() load) =>
        pumpApp(
          tester,
          const RecorderGate(RecorderGatePage.workbench),
          overrides: _fetchedBy(load),
        );

    testWidgets('shows that it loads until the recorder is there', (
      tester,
    ) async {
      final fetch = Completer<void>();
      await pumpGate(tester, () async {
        await fetch.future;
        await loadRecorder();
      });
      expect(find.byKey(RecorderGate.loadingKey), findsOneWidget);
      expect(find.byType(TaskWorkbenchScreen), findsNothing);
      fetch.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(RecorderGate.loadingKey), findsNothing);
      expect(find.byType(TaskWorkbenchScreen), findsOneWidget);
    });

    testWidgets('says that the fetch failed, and the second try opens it', (
      tester,
    ) async {
      var calls = 0;
      await pumpGate(tester, () async {
        calls++;
        if (calls == 1) throw StateError('offline');
        await loadRecorder();
      });
      await tester.pumpAndSettle();
      expect(find.byKey(RecorderGate.failedKey), findsOneWidget);
      expect(find.byType(ReadFailureBanner), findsOneWidget);
      await tester.tap(find.byKey(RecorderGate.retryKey));
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byKey(RecorderGate.failedKey), findsNothing);
      expect(find.byType(TaskWorkbenchScreen), findsOneWidget);
    });
  });

  group('the frame of the app', () {
    testWidgets('keeps the app and its state before, during and after the '
        'fetch', (tester) async {
      final fetch = Completer<void>();
      var calls = 0;
      final router = GoRouter(
        routes: [GoRoute(path: '/', builder: (_, _) => const SizedBox())],
      );
      addTearDown(router.dispose);
      await pumpApp(
        tester,
        Scaffold(body: RecorderFrame(router: router, child: const _Counter())),
        overrides: [
          recorderScopeProvider.overrideWithValue(canaryScope),
          ..._fetchedBy(() async {
            calls++;
            await fetch.future;
            await loadRecorder();
          }),
        ],
      );
      await tester.pump();
      await tester.tap(find.text('taps 0'));
      await tester.pump();
      expect(calls, 0, reason: 'nobody opened the recorder');

      ProviderScope.containerOf(tester.element(find.byType(_Counter)))
          .read(recorderOpenedProvider.notifier)
          .open();
      await tester.pump();
      expect(calls, 1);
      expect(find.byType(LiveIndicator), findsNothing);
      await tester.tap(find.text('taps 1'));
      await tester.pump();

      fetch.complete();
      await tester.pumpAndSettle();
      expect(find.byType(LiveIndicator), findsOneWidget);
      await tester.tap(find.text('taps 2'));
      await tester.pump();
      expect(find.text('taps 3'), findsOneWidget);
    });

    testWidgets('goes on without the layer when the fetch fails, and asks '
        'again at the next opening', (tester) async {
      var calls = 0;
      final c = await pumpPlayer(
        tester,
        overrides: _fetchedBy(() async {
          calls++;
          if (calls == 1) throw StateError('offline');
          await loadRecorder();
        }),
      );
      final before = warnings().length;
      c.read(recorderOpenedProvider.notifier).open();
      await tester.pumpAndSettle();
      expect(find.byType(LiveIndicator), findsNothing);
      expect(warnings().length, before + 1);
      expect(warnings().first, contains('goes on without it'));
      await tester.tap(find.byKey(const ValueKey(switchKey)));
      await tester.pumpAndSettle();
      expect(
        tester.widget<Switch>(find.byKey(const ValueKey(switchKey))).value,
        isTrue,
      );

      c.read(recorderOpenedProvider.notifier).open();
      await tester.pumpAndSettle();
      expect(calls, 2);
      expect(find.byType(LiveIndicator), findsOneWidget);
      await endPlayer(tester, c);
    });

    testWidgets('records the first tap after a recording has started', (
      tester,
    ) async {
      // The recorder's page is open, so its library is there: the layer comes
      // with the very next frame.
      final c = await pumpPlayer(
        tester,
        pages: const ['/me'],
        start: '/me',
        form: Scaffold(
          body: TextButton(
            key: const ValueKey(buttonKey),
            onPressed: () {},
            child: const Text('go'),
          ),
        ),
      );
      c.read(recorderOpenedProvider.notifier).open();
      await tester.pump();
      final recorder = c.read(recorderControllerProvider);
      expect(await recorder.start(scope: canaryScope), isTrue);
      await tester.tap(find.byKey(const ValueKey(buttonKey)));
      await tester.pumpAndSettle();
      final recording = (await recorder.stop())!;
      expect(
        recording.steps.map((s) => (s.action, s.target)),
        contains((RecorderActions.uiTap, buttonKey)),
      );
      await endPlayer(tester, c);
    });

    testWidgets('brings the layer for a guide that starts', (tester) async {
      final c = await pumpPlayer(tester, overrides: _fetchedBy(loadRecorder));
      expect(find.byType(LiveIndicator), findsNothing);
      final started = c
          .read(guideSessionProvider.notifier)
          .start(guideOf([performStep('g1', RecorderActions.uiTap, switchKey)]));
      expect(started, isTrue);
      await settleGuide(tester);
      expect(find.byType(LiveIndicator), findsOneWidget);
      await endPlayer(tester, c);
    });
  });

  group('at the start of the app', () {
    const id = '11111111111111111111111111111111';

    /// The name of the log [id] of [account].
    String keyOf(String account) =>
        '${recorderKeyPrefix(recorderAccountNamespace(
          backendUrl: 'https://test.invalid', userId: account))}$id';

    /// A whole recording without a step, made on [created].
    String log(DateTime created) =>
        '${jsonEncode({
          't': 'h', 'v': 1, 'id': id, 'created': created.millisecondsSinceEpoch, //
          'scope': 'x', 'contract': 1, 'platform': 'web', 'prerequisites': <Object>[],
        })}\n{"t":"g","seg":{"index":0,"start_ms":0}}\n';

    var fetched = 0;
    setUp(() => fetched = 0);

    /// An app that keeps its recordings in [storage] and has no recorder yet.
    ProviderContainer appOn(
      RecorderLogBackend storage, {
      Future<void> Function()? load,
    }) {
      final container = ProviderContainer(
        overrides: [
          bootedBackendUrlProvider.overrideWithValue('https://test.invalid'),
          sessionStateProvider.overrideWith(
            (ref) => Stream.value(ref.watch(_accountProvider)),
          ),
          currentAccountIdProvider.overrideWith(
            (ref) => ref.watch(_accountProvider),
          ),
          clockProvider.overrideWithValue(
            FixedClock(DateTime.utc(2026, 12, 23)),
          ), realClockProvider.overrideWithValue(
            FixedClock(DateTime.utc(2026, 12, 23)),
          ),
          recorderLogBackendProvider.overrideWithValue(storage),
          ..._fetchedBy(() async {
            fetched++;
            await (load ?? loadRecorder)();
          }),
        ],
      );
      addTearDown(container.dispose);
      // The root of the app listens, so another account is heard.
      container.listen(recordingsCleanedProvider, (_, _) {});
      return container;
    }

    test('a device without a recording fetches nothing', () async {
      final storage = MemoryRecorderLogBackend();
      // A guide, or a recording of somebody else, is none of this account.
      await storage.append(keyOf('u2'), log(DateTime.utc(2026, 8)));
      final app = appOn(storage);
      expect(await app.read(recordingsCleanedProvider.future), 0);
      expect(fetched, 0);
      expect(storage.logs, hasLength(1));
    });

    test('with a recording the recorder is fetched, and the recording goes '
        'when it is past', () async {
      final storage = MemoryRecorderLogBackend();
      await storage.append(keyOf('u1'), log(DateTime.utc(2026, 8)));
      expect(await appOn(storage).read(recordingsCleanedProvider.future), 1);
      expect(fetched, 1);
      expect(storage.logs, isEmpty);

      await storage.append(keyOf('u1'), log(DateTime.utc(2026, 12, 20)));
      expect(await appOn(storage).read(recordingsCleanedProvider.future), 0);
      expect(fetched, 2);
      expect(storage.logs, hasLength(1), reason: 'its time is not past');
    });

    test('another account that signs in is asked for as well', () async {
      final storage = MemoryRecorderLogBackend();
      await storage.append(keyOf('u2'), log(DateTime.utc(2026, 8)));
      final app = appOn(storage);
      expect(await app.read(recordingsCleanedProvider.future), 0);
      app.read(_accountProvider.notifier).signIn('u2');
      await app.read(sessionStateProvider.future);
      expect(await app.read(recordingsCleanedProvider.future), 1);
      expect(fetched, 1);
      expect(storage.logs, isEmpty);
    });

    test('parts of a deleted recording in a browser go as well', () async {
      SharedPreferences.setMockInitialValues({
        'task_recorder.${keyOf('u1')}/1': 'late\n',
      });
      final prefs = await SharedPreferences.getInstance();
      final app = appOn(PrefsRecorderLogBackend(prefs: Future.value(prefs)));
      expect(await app.read(recordingsCleanedProvider.future), 0);
      expect(fetched, 1);
      expect(prefs.getKeys(), isEmpty);
    });

    test('a recorder that cannot be fetched leaves everything and says so', () async {
      final storage = MemoryRecorderLogBackend();
      await storage.append(keyOf('u1'), log(DateTime.utc(2026, 8)));
      final app = appOn(storage, load: () async => throw StateError('offline'));
      expect(await app.read(recordingsCleanedProvider.future), 0);
      expect(warnings().first, contains('expired recordings stay for now'));
      expect(storage.logs, hasLength(1));
    });
  });
}
