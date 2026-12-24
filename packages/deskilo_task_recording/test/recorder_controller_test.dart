// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The recorder observes and never governs, for a host that is not Deskilo (a
// workshop): one causal timeline per epoch, a late outcome never reaches the
// next recording, and a store that fails, fills up or stalls makes the
// recording partial and leaves the command it observes exactly as it was.

import 'dart:async';

import 'package:deskilo_task_recording/deskilo_task_recording.dart';
import 'package:test/test.dart';

const _openStore = 'shop.open_store';
const _changeField = 'shop.change_field';
const _order = 'shop.order';
const _ordered = 'shop.ordered';
const _refused = 'shop.order_refused';
const _unknown = 'shop.order_unknown';
const _control = 'recorder.control';

/// The catalogue of the workshop.
const _workshop = ActionRegistry(
  contractVersion: 1,
  surfaces: [
    RecorderSurface('shop.store', page: '/store'),
    RecorderSurface('shop.anywhere'),
    RecorderSurface('recorder.controls', recorderControl: true),
  ],
  actions: [
    ActionSpec(
      _openStore,
      surface: 'shop.anywhere',
      kind: ActionKind.navigate,
      targets: {'/store', '/bench'},
      generic: GenericAction.openScreen,
    ),
    ActionSpec(
      _changeField,
      surface: 'shop.store',
      kind: ActionKind.fieldCommit,
      payloadFields: {'drawer'},
      targets: {'size', 'colour'},
    ),
    ActionSpec(
      _order,
      surface: 'shop.store',
      kind: ActionKind.submit,
      outcomes: {_ordered, _refused, _unknown},
    ),
    ActionSpec(_control, surface: 'recorder.controls', kind: ActionKind.select),
  ],
  outcomes: [
    OutcomeSpec(_ordered, state: ObservationState.confirmed),
    OutcomeSpec(_refused, state: ObservationState.refused),
    OutcomeSpec(_unknown, state: ObservationState.outcomeUnknown),
  ],
  prerequisites: [],
  safeFields: {
    'drawer': SafeField('drawer', {'left', 'right'}),
  },
  acceptsPage: _isPage,
);

bool _isPage(String page) => page == '/store' || page == '/bench';

/// The pages of the workshop.
class _Pages implements PageCatalogue {
  const _Pages();

  @override
  bool holds(String page) => _isPage(page);

  @override
  String? pageOf(String? pattern) =>
      pattern != null && holds(pattern) ? pattern : null;

  @override
  String? pageOpened(String? target, Map<String, String> payload) =>
      pageOf(target);

  @override
  String? pageOfSurface(String? id) => _workshop.surface(id)?.page;

  @override
  String? pageOfAction(String? id) =>
      pageOfSurface(_workshop.action(id)?.surface);

  @override
  String? entryOf(String page) => page;
}

/// A clock the tests advance by hand.
class _Clock {
  int ms = 0;
  int call() => ms;
  void tick([int by = 400]) => ms += by;
}

/// A log that keeps what it was told.
class _Log implements TaskLog {
  final lines = <String>[];

  @override
  void warn(String message, {Object? error, StackTrace? stackTrace}) =>
      lines.add('$message ${error ?? ''}');
}

/// A sink whose writes can fail or stall on demand.
class _Sink implements RecordingSink, RecordingWriter {
  int failAfter = 1 << 30;
  Completer<void>? stall;
  bool refuseBegin = false;
  bool discarded = false;
  final writes = <String>[];

  @override
  Future<RecordingWriter> begin(RecordingHeader header) async {
    if (refuseBegin) throw StateError('no space for ${header.scopeDigest}');
    writes.add('begin');
    return this;
  }

  Future<void> _write(String what) async {
    if (stall != null) await stall!.future;
    if (writes.length >= failAfter) throw StateError('full: a secret path');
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
  Future<void> discard() async => discarded = true;
}

const _scope = RecorderScope('one');

void main() {
  late _Clock clock;
  late _Sink sink;
  late _Log log;
  late RecorderController c;

  RecorderController recorder({
    RecordingLimits limits = const RecordingLimits(),
    String? initialPage = '/store',
  }) => RecorderController(
    sink: sink,
    platform: RecordingPlatform.linux,
    registry: _workshop,
    pages: const _Pages(),
    log: log,
    clock: clock.call,
    limits: limits,
    initialPage: initialPage,
  );

  setUp(() {
    clock = _Clock();
    sink = _Sink();
    log = _Log();
    c = recorder();
  });

  tearDown(() => c.dispose());

  test('a synchronous command yields attempt THEN outcome, once', () async {
    await c.start(scope: _scope);
    final token = c.attempt(_order);
    c
      ..outcome(token, _ordered)
      ..outcome(token, _refused); // a duplicate answer
    final steps = c.snapshot!.steps;
    expect(steps.map((s) => s.state), [
      ObservationState.attempted,
      ObservationState.confirmed,
    ]);
    expect(steps[1].op, steps[0].op);
  });

  test('a thrown command is recorded as outcome unknown', () async {
    await c.start(scope: _scope);
    final token = c.attempt(_order);
    c.outcome(token, _unknown);
    expect(c.snapshot!.steps.last.state, ObservationState.outcomeUnknown);
  });

  test('pause leaves a visible gap; resume opens a new segment', () async {
    await c.start(scope: _scope);
    clock.tick();
    c
      ..record(_openStore, target: '/store')
      ..pause();
    clock.tick();
    c
      ..record(_openStore, target: '/bench')
      ..resume();
    clock.tick();
    c.record(_changeField, target: 'size');
    final r = (await c.stop())!;
    expect(r.steps.map((s) => s.action), [_openStore, _changeField]);
    expect(r.segments.map((s) => (s.startMs, s.endMs)), [(0, 400), (800, 1200)]);
    expect(r.steps.last.segment, 1);
    expect(r.completeness, Completeness.complete);
  });

  test('a step stands on the page it opened, else on the page of its surface',
      () async {
    c = recorder(initialPage: null);
    await c.start(scope: _scope);
    c.record(_openStore, target: '/bench');
    expect(c.snapshot!.steps.single.page, '/bench');
    await c.stop();

    c = recorder(initialPage: null);
    await c.start(scope: _scope);
    c.record(_changeField, target: 'size');
    expect(c.snapshot!.steps.single.page, '/store');
    await c.stop();

    // A step no page can be found for ends the recording, truthfully.
    c = recorder(initialPage: '/elsewhere');
    expect(c.currentPage, isNull);
    await c.start(scope: _scope);
    c.record(_openStore, target: '/elsewhere');
    expect(c.status.endReason, RecordingEndReason.referenceMissing);
  });

  test('only the declared fields and their known values are kept', () async {
    await c.start(scope: _scope);
    c.record(
      _changeField,
      target: 'size',
      payload: {'drawer': 'left', 'member': 'Ada'},
    );
    c.record(_changeField, target: 'colour', payload: {'drawer': 'my own'});
    expect(c.snapshot!.steps.map((s) => s.payload.values), [
      {'drawer': 'left'},
      {'drawer': 'withheld'},
    ]);
  });

  test('a late outcome after stop and restart never enters the new one',
      () async {
    await c.start(scope: _scope);
    final token = c.attempt(_order);
    final first = (await c.stop())!;
    expect(
      first.completeness,
      Completeness.partial,
      reason: 'an unanswered attempt is not a complete task',
    );
    await c.start(scope: _scope);
    expect(c.epoch, greaterThan(token!.epoch));
    c.outcome(token, _ordered); // arrives late
    expect((await c.stop())!.steps, isEmpty);
  });

  test('discard throws the recording away, in the store too', () async {
    await c.start(scope: _scope);
    final token = c.attempt(_order);
    await c.discard();
    c.outcome(token, _ordered);
    expect(c.state, RecorderState.idle);
    expect(c.snapshot, isNull);
    expect(sink.discarded, isTrue);
  });

  test('another scope ends the recording; the same digest does not', () async {
    await c.start(scope: _scope);
    c
      ..record(_openStore, target: '/store')
      ..scopeChanged(RecorderScope(['o', 'ne'].join()));
    expect(c.state, RecorderState.recording);
    c
      ..scopeChanged(const RecorderScope('two'))
      ..record(_openStore, target: '/bench');
    final r = (await c.stop())!;
    expect(r.endReason, RecordingEndReason.scopeChanged);
    expect(r.completeness, Completeness.partial);
    expect(r.steps, hasLength(1));
  });

  test('rapid taps and rebuilds are one step; field commits coalesce',
      () async {
    await c.start(scope: _scope);
    for (var i = 0; i < 5; i++) {
      c.record(_openStore, target: '/store');
      clock.tick(10);
    }
    for (var i = 0; i < 20; i++) {
      clock.tick(1000);
      c.record(_changeField, target: 'size');
    }
    c
      ..record(_changeField, target: 'colour')
      // Two command attempts are two attempts, however fast.
      ..attempt(_order)
      ..attempt(_order);
    final steps = c.snapshot!.steps;
    expect(steps, hasLength(5));
    expect(steps.where((s) => s.isAttempt).map((s) => s.op), ['op1', 'op2']);
  });

  test('the recorder\'s own controls are never recorded', () async {
    await c.start(scope: _scope);
    c
      ..record(_control)
      ..unrecorded(surface: 'recorder.controls');
    expect(c.snapshot!.steps, isEmpty);
  });

  test('protected and unknown surfaces leave markers, not contents', () async {
    await c.start(scope: _scope);
    c
      ..excluded(ProtectedSurface.payment)
      ..excluded(ProtectedSurface.payment)
      ..record('payments.enter_card', payload: {'card': '4000 1234'})
      ..unrecorded(surface: 'somewhere.else');
    final steps = c.snapshot!.steps;
    expect(steps.map((s) => s.kind), [StepKind.excluded, StepKind.unrecorded]);
    expect(steps.first.protectedCategory, ProtectedSurface.payment);
    expect(steps.last.surface, isNull);
  });

  test('a note is the person\'s own, bounded and labelled', () async {
    await c.start(scope: _scope, title: '  Order\x00 a part  ');
    c
      ..annotate('x' * 2000)
      ..annotate('   ');
    final r = c.snapshot!;
    expect(r.title, 'Order  a part');
    expect(r.steps.single.kind, StepKind.annotation);
    expect(r.steps.single.note!.length, const RecordingLimits().maxNoteLength);
  });

  group('limits end the recording, truthfully', () {
    /// Records under [limits] until they stop it; answers the steps kept.
    Future<int> kept(RecordingLimits limits) async {
      c = recorder(limits: limits);
      await c.start(scope: _scope);
      for (var i = 0; i < 10; i++) {
        clock.tick(1000);
        c.record(_openStore, target: '/store');
      }
      expect(c.status.endReason, RecordingEndReason.limitReached);
      expect(c.snapshot!.completeness, Completeness.partial);
      return c.snapshot!.steps.length;
    }

    test('steps', () async {
      expect(await kept(const RecordingLimits(maxSteps: 3)), 3);
    });

    test('duration', () async {
      const limits = RecordingLimits(maxDuration: Duration(seconds: 1));
      expect(await kept(limits), 1);
    });

    test('bytes', () async {
      expect(await kept(const RecordingLimits(maxBytes: 400)), lessThan(10));
    });

    test('segments', () async {
      c = recorder(limits: const RecordingLimits(maxSegments: 2));
      await c.start(scope: _scope);
      c
        ..pause()
        ..resume()
        ..pause()
        ..resume();
      expect(c.status.endReason, RecordingEndReason.limitReached);
    });
  });

  group('a failing store never touches the task', () {
    test('a full disk ends the recording as partial; commands run once',
        () async {
      sink.failAfter = 3;
      await c.start(scope: _scope);
      var runs = 0;
      for (var i = 0; i < 6; i++) {
        clock.tick(1000);
        final token = c.attempt(_order);
        runs++;
        c.outcome(token, _ordered);
        await Future<void>.delayed(Duration.zero);
      }
      expect(runs, 6);
      expect(c.status.endReason, RecordingEndReason.storageFailed);
      expect((await c.stop())!.completeness, Completeness.partial);
      // The log says it failed, and says nothing the error carried.
      expect(log.lines.join('\n'), contains('recording stopped'));
      expect(log.lines.join('\n'), isNot(contains('secret')));
    });

    test('a stalled disk is a bounded queue, then a stop', () async {
      sink.stall = Completer<void>();
      c = recorder(limits: const RecordingLimits(maxQueuedWrites: 8));
      await c.start(scope: _scope);
      for (var i = 0; i < 50; i++) {
        clock.tick(1000);
        c.record(_openStore, target: '/store');
      }
      expect(c.status.endReason, RecordingEndReason.storageFailed);
      expect(c.snapshot!.steps.length, lessThan(10));
      sink.stall!.complete();
    });

    test('a store that will not open refuses the start, quietly', () async {
      sink.refuseBegin = true;
      expect(await c.start(scope: _scope), isFalse);
      expect(c.state, RecorderState.idle);
      expect(c.attempt(_order), isNull);
      expect(log.lines.single, contains('could not open a recording'));
    });

    test('a stop whose end line fails is partial, not complete', () async {
      await c.start(scope: _scope);
      c.record(_openStore, target: '/store');
      await Future<void>.delayed(Duration.zero);
      sink.failAfter = sink.writes.length + 1; // the segment close passes
      final r = (await c.stop())!;
      expect(r.endReason, RecordingEndReason.storageFailed);
      expect(r.completeness, Completeness.partial);
    });
  });

  test('a second start while live is refused; an ended one restarts clean',
      () async {
    expect(await c.start(scope: _scope), isTrue);
    expect(await c.start(scope: _scope), isFalse);
    c.record(_openStore, target: '/store');
    await c.stop();
    expect(await c.start(scope: _scope), isTrue);
    expect(c.snapshot!.steps, isEmpty);
    expect(c.snapshot!.segments.single.startMs, 0);
  });

  test('changes announce each state for the indicator', () async {
    final seen = <RecorderState>{};
    final sub = c.changes.listen((s) => seen.add(s.state));
    await c.start(scope: _scope);
    c
      ..pause()
      ..resume();
    await c.stop();
    await sub.cancel();
    expect(seen, {
      RecorderState.recording,
      RecorderState.paused,
      RecorderState.ended,
    });
  });
}
