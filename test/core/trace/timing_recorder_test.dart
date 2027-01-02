// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4731 T2 -- where a form's time goes, measured on the device: the form's own time runs until its first frame has
// shown and every provider it started has answered; the spans it waited for are kept above the installation's shortest,
// the form's own always; what leaves is cleaned as the server cleans it; a form left early is recorded as it stood; the
// sender sends in batches with the device and launch, every five minutes and when the app goes out of sight, drops what
// cannot go and says so once; and nothing is measured unless somebody is signed in, the business turned form timings on
// and the Privacy switch allows it.
import 'package:deskilo/app/timing_reporting_wiring.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:deskilo/core/trace/timings/timing_hooks.dart';
import 'package:deskilo/core/trace/timings/timing_recorder.dart';
import 'package:deskilo/core/trace/timings/timing_sender.dart';
import 'package:deskilo/core/trace/trace_report_device.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../looking_around/look_samples.dart';

class _Clock {
  DateTime at = DateTime.utc(2026, 12, 8, 9);
  DateTime now() => at;
  void pass(int ms) => at = at.add(Duration(milliseconds: ms));
}

class _Store implements TraceReportDeviceStore {
  _Store({required this.on});
  final bool on;
  @override
  Future<String> deviceId() async => 'device-test-0001';
  @override
  Future<bool> enabled() async => on;
  @override
  Future<void> setEnabled({required bool on}) async {}
}

void main() {
  late _Clock clock;
  late TimingRecorder recorder;
  setUp(() {
    clock = _Clock();
    recorder = TimingRecorder(now: clock.now, minMs: () => 50);
  });

  test('a form\'s time runs until it has shown and everything it loads has answered', () {
    recorder
      ..open('/money/invoices/:id')
      ..loading('invoices');
    clock.pass(30);
    recorder.shown();
    clock.pass(470);
    recorder.loaded('invoices', 'invoicesProvider');
    final spans = recorder.take(10);
    expect(
      [for (final s in spans) (s.kind, s.label, s.startedMs, s.durationMs)],
      [
        (TimingKind.provider, 'invoicesProvider', 0, 500),
        (TimingKind.screen, '', 0, 500),
      ],
    );
  });

  test('a span shorter than the shortest kept is not recorded; the form\'s own time always is', () {
    recorder
      ..open('/calendar')
      ..loading('p');
    clock.pass(10);
    recorder
      ..loaded('p', 'quickProvider')
      ..shown();
    expect([for (final s in recorder.take(10)) s.kind], [TimingKind.screen]);
  });

  test('what leaves is cleaned as the server cleans it', () {
    expect(
      cleanTimingText(
        '/money/invoices/0d6f3b0c-1c2d-4e5f-8a9b-0c1d2e3f4a5b?filter=ana@example.test',
        120,
      ),
      '/money/invoices/:id',
    );
    expect(
      cleanTimingText(
        'invoice_detail_v1 page 123456 for jean.dupont@example.test',
        80,
      ),
      'invoice_detail_v1 page :n for :email',
    );
  });

  test('a form left before everything answered is recorded as it stood', () {
    recorder
      ..open('/bi')
      ..loading('slow')
      ..shown();
    clock.pass(800);
    recorder.open('/calendar');
    final first = recorder.take(10).single;
    expect((first.route, first.label, first.durationMs), ('/bi', 'left', 800));
  });

  test('spans are taken in batches, and the oldest go first when the waiting line is full', () {
    final small = TimingRecorder(now: clock.now, minMs: () => 0, capacity: 3)
      ..open('/a');
    for (var i = 0; i < 5; i++) {
      small.span(TimingKind.task, 'task $i', clock.now());
    }
    expect([for (final s in small.take(2)) s.label], ['task 2', 'task 3']);
    expect(small.waiting, 1);
  });

  test('a task is timed only while form timings are on; a call is named by its function or table', () async {
    expect(await traceTask('pdf', () async => 1), 1);
    TimingHooks.recorder = recorder;
    addTearDown(() => TimingHooks.recorder = null);
    recorder.open('/bi');
    await traceTask('bi report pdf', () async => clock.pass(300));
    expect(recorder.take(10).single.label, 'bi report pdf');
    expect(
      timingCallName(
        Uri.parse('https://x.test/rest/v1/rpc/invoice_detail_v1?id=eq.1'),
      ),
      'rpc/invoice_detail_v1',
    );
    expect(
      timingCallName(Uri.parse('https://x.test/rest/v1/invoices?select=*')),
      'invoices',
    );
  });

  test('the sender sends a batch with the device and launch, drops what cannot go and says so once', () async {
    final sent = <(String, Map<String, Object>, int)>[];
    final warned = <String>[];
    var fail = false;
    final sender = TimingSender(
      recorder: recorder,
      // the wiring's send: the business and the device's details beside the rows
      send: (rows) async {
        if (fail) throw StateError('offline');
        sent.add((
          'ws-1',
          const {
            'device_id': 'device-test-0001',
            'launch_id': 'launch-test-0001',
          },
          rows.length,
        ));
        return 'stored';
      },
      batchMax: () => 200,
      warn: (m, [e, st]) => warned.add(m),
      every: const Duration(hours: 1),
    );
    addTearDown(sender.dispose);
    recorder
      ..open('/bi')
      ..shown();
    await sender.flush();
    expect(sent.single.$1, 'ws-1');
    expect(sent.single.$2['launch_id'], 'launch-test-0001');
    fail = true;
    recorder
      ..open('/calendar')
      ..shown();
    await sender.flush();
    recorder
      ..open('/money')
      ..shown();
    await sender.flush();
    expect(warned, hasLength(1));
    expect(
      recorder.waiting,
      0,
      reason: 'what could not go is dropped, never resent',
    );
  });

  /// A sender of [recorder] that notes the size of each batch in [sent] and fails while [offline] says so.
  TimingSender senderOf(List<int> sent, {int batch = 200, bool Function()? offline}) => TimingSender(
    recorder: recorder,
    send: (rows) async {
      if (offline?.call() ?? false) throw StateError('offline');
      sent.add(rows.length);
      // a sending is a server call: it leaves a span of its own behind
      recorder.span(TimingKind.rpc, 'rpc/submit', clock.now().subtract(const Duration(seconds: 1)));
      return 'stored';
    },
    batchMax: () => batch,
    warn: (_, [_, _]) {},
  );

  /// [count] spans that wait to be sent.
  void waiting(int count) {
    recorder.open('/bi');
    for (var i = 0; i < count; i++) {
      recorder.span(TimingKind.task, 'task $i', clock.now().subtract(const Duration(seconds: 1)));
    }
  }

  test('all that waits leaves in batches; what the sendings leave behind waits for the next time', () async {
    final sent = <int>[];
    final sender = senderOf(sent, batch: 10);
    addTearDown(sender.dispose);
    waiting(25);
    await sender.flush();
    expect(sent, [10, 10, 5]);
    expect(recorder.waiting, 3);
  });

  test('the first batch that cannot go is dropped and ends the sending', () async {
    final sent = <int>[];
    final sender = senderOf(sent, batch: 10, offline: () => true);
    addTearDown(sender.dispose);
    waiting(25);
    await sender.flush();
    expect(sent, isEmpty);
    expect(recorder.waiting, 15);
  });

  testWidgets('what waits leaves after five minutes, and at once when the app goes out of sight', (tester) async {
    final sent = <int>[];
    final sender = senderOf(sent);
    waiting(2);
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(sent, isEmpty);
    await tester.pump(const Duration(seconds: 1));
    expect(sent, [2]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.idle();
    expect(sent, [2, 1]);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    sender.dispose();
  });

  group('nothing is measured unless everything allows it', () {
    const ws = Workspace(
      id: 'ws-1',
      name: 'Timed',
      countryCode: 'FR',
      currencyCode: 'EUR',
      timezone: 'Europe/Paris',
      inviteCode: 'x',
    );
    Future<String?> spaceWith({
      required bool switchOn,
      required bool featureOn,
      String? user = 'u-1',
      bool visit = false,
    }) async {
      final container = ProviderContainer(
        overrides: [
          authStateProvider.overrideWith((ref) => Stream.value(user)),
          if (visit) lookVisitProvider.overrideWith(SampleVisitGoesOn.new),
          traceReportDeviceStoreProvider.overrideWithValue(
            _Store(on: switchOn),
          ),
          enabledFeaturesSyncProvider.overrideWithValue({
            if (featureOn) WorkspaceFeature.performanceTraces,
          }),
          currentWorkspaceProvider.overrideWith((ref) async => ws),
        ],
      );
      addTearDown(container.dispose);
      container.listen(timingSpaceProvider, (_, _) {});
      await container.read(authStateProvider.future);
      await container.read(traceReportsSwitchProvider.future);
      await container.read(currentWorkspaceProvider.future);
      return container.read(timingSpaceProvider);
    }

    test('the business turned it on and the Privacy switch allows it: measured for that business', () async {
      expect(await spaceWith(switchOn: true, featureOn: true), 'ws-1');
    });
    test('the business left it off: nothing', () async {
      expect(await spaceWith(switchOn: true, featureOn: false), isNull);
    });
    test('the person switched error reports off: nothing', () async {
      expect(await spaceWith(switchOn: false, featureOn: true), isNull);
    });
    test('a visit to the made-up businesses: nothing, as nobody\'s forms are used there', () async {
      expect(await spaceWith(switchOn: true, featureOn: true, visit: true), isNull);
    });
    test('nobody signed in: nothing', () async {
      expect(
        await spaceWith(switchOn: true, featureOn: true, user: null),
        isNull,
      );
    });
  });

  test('a kind sent back is read by its name; one this app does not know is unknown', () {
    expect(TimingKind.of('rpc'), TimingKind.rpc);
    expect(TimingKind.of('gpu'), TimingKind.unknown);
  });
}
