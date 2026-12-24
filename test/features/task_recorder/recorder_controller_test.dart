// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorder as this app binds it: its actions and pages, its store on this
// device, the digest of an account and an installation, and the app's log.
// What the recorder does for any host is tested in its package
// (packages/deskilo_task_recording/test/recorder_controller_test.dart).
import 'package:deskilo/core/cache/cache_scope.dart' show cacheDigest;
import 'package:deskilo/core/trace/trace_logger.dart';
import 'package:deskilo/features/task_recorder/application/app_recorder.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/domain/action_registry.dart';
import 'package:deskilo_task_recording/recording_sink.dart';
import 'package:deskilo_task_recording/task_recording.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import 'fixtures/recording_fixtures.dart';

/// A sink whose disk is full after [failAfter] writes.
class FlakySink implements RecordingSink, RecordingWriter {
  int failAfter = 1 << 30;
  final writes = <String>[];

  @override
  Future<RecordingWriter> begin(RecordingHeader header) async {
    writes.add('begin');
    return this;
  }

  Future<void> _write(String what) async {
    if (writes.length >= failAfter) throw StateError('disk full $kCanaryPassword');
    writes.add(what);
  }

  @override
  Future<void> segment(RecordingSegment segment) => _write('segment');
  @override
  Future<void> step(RecordedStep step) => _write('step');
  @override
  Future<void> end(RecordingEndReason reason, Completeness completeness) =>
      _write('end');
  @override
  Future<void> discard() async {}
}

void main() {
  late StepClock clock;
  late MemoryRecorderLogBackend backend;
  late RecorderStore store;
  late RecorderController c;

  setUp(() {
    clock = StepClock();
    backend = MemoryRecorderLogBackend();
    store = RecorderStore(backend: backend, namespace: canaryNamespace);
    c = fixtureController(store, clock);
  });

  tearDown(() => c.dispose());

  /// What an ordinary booking command does; the recorder must not
  /// change how many times it runs or what it returns.
  var commandRuns = 0;
  String runCommand() {
    commandRuns++;
    return 'booked';
  }

  test('nothing is recorded before an explicit start', () async {
    c.record(RecorderActions.openReserve);
    expect(c.attempt(RecorderActions.confirmBooking), isNull);
    expect(c.snapshot, isNull);
    expect(backend.logs, isEmpty);
  });

  test('pause leaves a visible gap; resume opens a new segment', () async {
    await c.start(scope: canaryScope);
    clock.tick();
    c
      ..record(RecorderActions.openReserve)
      ..pause();
    clock.tick();
    c
      ..record(RecorderActions.selectDate, payload: {'date_relation': 'today'})
      ..resume();
    clock.tick();
    c.record(RecorderActions.selectPeriod, payload: {'period': 'morning'});
    final r = (await c.stop())!;
    expect(r.steps.map((s) => s.action), [
      RecorderActions.openReserve,
      RecorderActions.selectPeriod,
    ]);
    expect(r.segments.length, 2);
    expect(r.segments[0].endMs, 400);
    expect(r.segments[1].startMs, 800);
    expect(r.steps.last.segment, 1);
    expect(r.completeness, Completeness.complete);
    final stored = (await store.list()).single;
    expect(stored.status, StoredStatus.ended);
    expect(stored.recording!.segments, r.segments);
  });

  test('discard throws the recording away, on disk too; late results drop',
      () async {
    await c.start(scope: canaryScope);
    final token = c.attempt(RecorderActions.confirmBooking);
    await c.discard();
    c.outcome(token, RecorderOutcomes.bookingConfirmed);
    expect(c.state, RecorderState.idle);
    expect(c.snapshot, isNull);
    expect(await store.list(), isEmpty);
  });

  test('the digests are the ones the recordings on a device carry', () {
    const url = 'https://desk.invalid';
    expect(
      recorderScopeOf(backendUrl: url, userId: 'u1').digest,
      cacheDigest('task-recorder-scope-v2', [url, 'u1'], 32),
    );
    expect(
      recorderAccountNamespace(backendUrl: url, userId: 'u1'),
      cacheDigest('task-recorder-account-v1', [url, 'u1'], 32),
    );
  });

  test('a scope change ends the recording before the new scope enters',
      () async {
    await c.start(scope: canaryScope);
    c.record(RecorderActions.openReserve);
    // Same user id, another installation: another scope.
    final elsewhere = recorderScopeOf(
        backendUrl: 'https://other.invalid', userId: kCanaryUserId);
    expect(elsewhere, isNot(canaryScope));
    c.scopeChanged(canaryScope); // the same scope changes nothing
    expect(c.state, RecorderState.recording);
    c
      ..scopeChanged(elsewhere)
      ..record(RecorderActions.selectDate, payload: {'date_relation': 'today'});
    final r = (await c.stop())!;
    expect(r.endReason, RecordingEndReason.scopeChanged);
    expect(r.completeness, Completeness.partial);
    expect(r.steps.length, 1);

    // Signing out is a scope change too.
    await c.start(scope: canaryScope);
    c.scopeChanged(null);
    expect(c.status.endReason, RecordingEndReason.scopeChanged);
  });

  test('the recorder\'s own controls are never recorded', () async {
    await c.start(scope: canaryScope);
    c
      ..record(RecorderActions.recorderControl)
      ..unrecorded(surface: RecorderSurfaces.recorderControls);
    expect(c.snapshot!.steps, isEmpty);
  });

  group('a failing store never touches the task', () {
    test('a full disk ends the recording as partial; commands run once',
        () async {
      TraceLogger.instance = TraceLogger();
      final sink = FlakySink()..failAfter = 3;
      c = fixtureController(sink, clock);
      await c.start(scope: canaryScope);
      commandRuns = 0;
      for (var i = 0; i < 6; i++) {
        clock.tick(1000);
        final token = c.attempt(RecorderActions.confirmBooking);
        expect(runCommand(), 'booked');
        c.outcome(token, RecorderOutcomes.bookingConfirmed);
        await Future<void>.delayed(Duration.zero);
      }
      expect(commandRuns, 6);
      expect(c.status.endReason, RecordingEndReason.storageFailed);
      expect((await c.stop())!.completeness, Completeness.partial);
      // The trace says it failed, and says nothing the error carried.
      final log = TraceLogger.instance.entries
          .map((e) => '${e.message} ${e.error}')
          .join('\n');
      expect(log, contains('recording stopped'));
      expect(log, isNot(contains(kCanaryPassword)));
    });
  });
}
