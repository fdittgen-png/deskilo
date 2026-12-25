// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules -- a file goes through its steps, stops where it must and goes on where the server stands
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/take_on/application/take_on_hand_over.dart';
import 'package:deskilo/features/take_on/application/take_on_request_id.dart';
import 'package:deskilo/features/take_on/application/take_on_run.dart';
import 'package:deskilo/features/take_on/data/in_memory_take_on_repository.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'take_on_wire.dart';

const _ws = 'ws';

/// Hands [file] over as the page does and begins [run] with it.
Future<TakeOnProgress> _bring(TakeOnRepository server, TakeOnRun run, TakeOnFile file) async {
  final id = await TakeOnHandOver(server).handOver(_ws, file);
  return run.open((await server.batches(_ws)).firstWhere((b) => b.id == id));
}

/// A file of 1000 lines, none of them checked, as the list has it.
final _batch = TakeOnBatch(
  id: 'b',
  kind: TakeOnKind.customers,
  fileName: 'a.xlsx',
  state: TakeOnState.staged,
  counts: const TakeOnCounts(rows: 1000),
  broughtAt: DateTime(2026),
);

/// A server whose answers are given one after the other.
class _Told implements TakeOnRepository {
  _Told(this.answers);

  final List<Object> answers;
  final calls = <String>[];

  Future<TakeOnStanding> _next(String what) async {
    calls.add(what);
    final answer = answers.removeAt(0);
    if (answer is TakeOnFailure) throw answer;
    return answer as TakeOnStanding;
  }

  @override
  Future<TakeOnStanding> stage(String workspaceId, TakeOnFile file, {required String requestId}) => _next('stage');

  @override
  Future<TakeOnStanding> check(String workspaceId, String batchId) => _next('check');

  @override
  Future<TakeOnStanding> apply(String workspaceId, String batchId) => _next('apply');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// An answer with [left] lines to check and [toWrite] lines to write of 1000.
TakeOnStanding _answer(int left, int toWrite, {TakeOnState state = TakeOnState.staged, bool replayed = false}) =>
    TakeOnStanding(
      batchId: 'b',
      kind: TakeOnKind.customers,
      fileName: 'a.xlsx',
      state: state,
      counts: TakeOnCounts(rows: 1000, accepted: 1000 - left),
      left: left,
      toWrite: toWrite,
      written: 1000 - left - toWrite,
      replayed: replayed,
    );

void main() {
  test('a file is checked to its last line and waits there; adding it is the word of the person', () async {
    final wire = TakeOnWire();
    final told = <(TakeOnStep, int, int)>[];
    final run = TakeOnRun(wire, _ws, onChange: (p) => told.add((p.step, p.done, p.all)));

    final checked = await _bring(wire, run, customersFile(450));
    expect(wire.calls, ['stage', 'check', 'check', 'check'], reason: 'a check never adds');
    expect((checked.step, checked.working, checked.failure), (TakeOnStep.checked, false, null));
    expect(checked.standing!.counts, const TakeOnCounts(rows: 450, accepted: 449, refused: 1));
    expect(told.toSet(), containsAll([(TakeOnStep.checking, 201, 450), (TakeOnStep.checking, 401, 450)]));

    told.clear();
    final added = await run.add();
    expect((added.step, added.done, added.all), (TakeOnStep.added, 449, 449));
    expect(
      told.toSet(),
      containsAll([(TakeOnStep.adding, 0, 449), (TakeOnStep.adding, 200, 449), (TakeOnStep.adding, 400, 449)]),
    );
    expect(wire.calls.skip(4), ['apply', 'apply', 'apply']);
  });

  for (final answerOnly in [true, false]) {
    final how = answerOnly ? 'only the answer is lost' : 'the call never arrived';

    test('the connection is lost while a file is checked, and it goes on where the server stands: $how', () async {
      final whole = await () async {
        final server = TakeOnWire();
        return _bring(server, TakeOnRun(server, _ws), customersFile(900));
      }();
      final wire = TakeOnWire(losesAt: {4}, answerOnly: answerOnly);
      final run = TakeOnRun(wire, _ws);

      final stopped = await _bring(wire, run, customersFile(900));
      expect(stopped.failure, isA<TakeOnNotReached>());
      expect(
        (stopped.step, stopped.working, stopped.done),
        (TakeOnStep.checking, false, 401),
        reason: 'the last known',
      );

      final again = await run.check();
      expect((again.step, again.failure), (TakeOnStep.checked, null));
      expect(again.standing!.counts, whole.standing!.counts);
      expect(wire.calls.where((c) => c == 'stage'), hasLength(1));
    });

    test('the connection is lost while a file is added, and no line is added twice: $how', () async {
      final wire = TakeOnWire(losesAt: {5 + 3}, answerOnly: answerOnly);
      final run = TakeOnRun(wire, _ws);
      await _bring(wire, run, customersFile(750));
      expect(wire.calls, hasLength(5));

      final stopped = await run.add();
      expect(stopped.failure, isA<TakeOnNotReached>());
      expect((stopped.step, stopped.done, stopped.all), (TakeOnStep.adding, 400, 749));
      final before = (await wire.records(_ws)).nonNulls.toList();
      expect(before, hasLength(answerOnly ? 600 : 400));

      final added = await run.add();
      expect((added.step, added.done, added.failure), (TakeOnStep.added, 749, null));
      final after = await wire.records(_ws);
      expect(after.take(before.length), before, reason: 'what stood stays as it was');
      expect(after.toSet(), hasLength(749));
      expect(after, hasLength(749));
    });
  }

  test('after the app was closed a run of its own goes on from the list of files', () async {
    final wire = TakeOnWire(losesAt: {7});
    final early = TakeOnRun(wire, _ws);
    await _bring(wire, early, customersFile(700));
    await early.add();
    expect((await wire.batches(_ws)).single.state, TakeOnState.applying);

    final later = TakeOnRun(wire, _ws);
    final opened = await later.open((await wire.batches(_ws)).single);
    expect((opened.step, opened.done, opened.all), (TakeOnStep.adding, 400, 699), reason: 'it waits for the person');
    expect((await later.add()).step, TakeOnStep.added);
    expect((await wire.records(_ws)).toSet(), hasLength(699));
  });

  test('a file whose answer was lost is handed over under the same request', () async {
    final wire = TakeOnWire(losesAt: {1});
    await expectLater(TakeOnHandOver(wire).handOver(_ws, customersFile(10)), throwsA(isA<TakeOnNotReached>()));
    final again = await _bring(wire, TakeOnRun(wire, _ws), customersFile(10));
    expect(again.step, TakeOnStep.checked);
    expect(wire.requestIds.toSet(), hasLength(1));
    expect(await wire.batches(_ws), hasLength(1));
  });

  test('the request id is a uuid of the file and of what the request says', () {
    final id = takeOnRequestId(customersFile(3));
    expect(id, matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-8[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')));
    expect(takeOnRequestId(customersFile(3)), id);
    expect(takeOnRequestId(customersFile(3, sha: 'b')), isNot(id));
    expect(takeOnRequestId(customersFile(3, name: 'b.xlsx')), isNot(id), reason: 'the server refuses it under the old id');
  });

  test('the same file again is the same batch and offers nothing to add', () async {
    final wire = TakeOnWire();
    final first = TakeOnRun(wire, _ws);
    await _bring(wire, first, customersFile(30));
    final added = await first.add();
    for (final name in ['a.xlsx', 'renamed.xlsx']) {
      final again = await _bring(wire, TakeOnRun(wire, _ws), customersFile(30, name: name));
      expect(again.standing!.batchId, added.standing!.batchId);
      expect((again.step, again.standing!.toWrite), (TakeOnStep.added, 0));
    }
    final calls = wire.calls.length;
    await first.add();
    expect(wire.calls, hasLength(calls), reason: 'nothing to add, nothing to ask');
  });

  test('two calls never run at the same time', () async {
    final wire = TakeOnWire();
    final run = TakeOnRun(wire, _ws);
    await TakeOnHandOver(wire).handOver(_ws, customersFile(450));
    final batch = (await wire.batches(_ws)).single;
    await Future.wait([run.open(batch), run.check(), run.add(), run.add()]);
    expect(wire.most, 1);
    expect(wire.calls, ['stage', 'check', 'check', 'check', 'check', 'apply', 'apply', 'apply']);
    expect(run.progress.step, TakeOnStep.added);
  });

  test('a server that never finishes is not asked for ever', () async {
    final checking = _Told([_answer(800, 200), _answer(800, 200)]);
    final stopped = await TakeOnRun(checking, _ws).open(_batch);
    expect(stopped.failure, isA<TakeOnNeverDone>().having((f) => f.open, 'open', 800));
    expect(checking.calls, ['check', 'check']);

    final adding = _Told([_answer(0, 1000), _answer(0, 1000, state: TakeOnState.applying)]);
    final run = TakeOnRun(adding, _ws);
    await run.open(_batch);
    expect((await run.add()).failure, isA<TakeOnNeverDone>().having((f) => f.open, 'open', 1000));
  });

  test('nothing is added before every line is checked', () async {
    final server = _Told([const TakeOnNotReached(TransportFailure('gone'))]);
    final run = TakeOnRun(server, _ws);
    await run.open(_batch);
    final refused = await run.add();
    expect(refused.failure, isA<TakeOnRefused>().having((f) => f.why, 'why', TakeOnRefusal.batchUnchecked));
    expect(server.calls, isNot(contains('apply')));
  });

  test('a file that was taken back is not asked about by itself', () async {
    final back = TakeOnBatch(
      id: 'b',
      kind: TakeOnKind.customers,
      fileName: 'a.xlsx',
      state: TakeOnState.undone,
      counts: const TakeOnCounts(rows: 1000),
      broughtAt: DateTime(2026),
    );
    final quiet = _Told([]);
    expect((await TakeOnRun(quiet, _ws).open(back)).step, TakeOnStep.takenBack);
    expect(quiet.calls, isEmpty);
  });

  test('values the server has emptied meanwhile stop the run, and nothing is handed over by itself', () async {
    const gone = TakeOnRefused(TakeOnRefusal.batchValuesGone);
    final server = _Told([gone]);
    expect((await TakeOnRun(server, _ws).open(_batch)).failure, same(gone));
    expect(server.calls, ['check']);
  });

  test('the first look says what the list knows: what waits, and how far a file is', () {
    TakeOnProgress first(TakeOnState state, TakeOnCounts counts, {int? waiting}) => TakeOnProgress.first(
      TakeOnBatch(
        id: 'b',
        kind: TakeOnKind.customers,
        fileName: 'a.xlsx',
        state: state,
        counts: counts,
        waiting: waiting,
        broughtAt: DateTime(2026),
      ),
    );
    const counts = TakeOnCounts(rows: 1200, accepted: 1180, refused: 15, known: 5);
    final adding = first(TakeOnState.applying, counts, waiting: 780);
    expect((adding.step, adding.standing!.toWrite), (TakeOnStep.adding, 780));
    final checked = first(TakeOnState.staged, counts);
    expect((checked.step, checked.standing!.toWrite), (TakeOnStep.checked, 1180));
    expect(first(TakeOnState.applied, counts).step, TakeOnStep.added);
    final open = first(TakeOnState.staged, const TakeOnCounts(rows: 1200, refused: 3));
    expect((open.step, open.done, open.all), (TakeOnStep.staged, 3, 1200));
  });

  group('in memory', () {
    TakeOnFile stock(String sha, List<(String, String)> lines) => TakeOnFile(
      kind: TakeOnKind.stock,
      name: 's.xlsx',
      sha256: sha * 64,
      lines: [
        for (final (i, (item, place)) in lines.indexed)
          TakeOnLine(i + 2, {'item': item, 'place': place, 'quantity': '1'}),
      ],
    );

    test('a repeated key names the other line, and a key brought before is known', () async {
      final server = InMemoryTakeOnRepository();
      final run = TakeOnRun(server, _ws);
      final first = await _bring(server, run, customersFile(8));
      final refused = await server.lines(_ws, first.standing!.batchId, filter: TakeOnFilter.refused);
      expect(
        (refused.rows.single.line, refused.rows.single.refusal!.reason, refused.rows.single.refusal!.otherLine),
        (7, 'repeated', 2),
      );
      await run.add();
      final records = await server.allLines(_ws, first.standing!.batchId, filter: TakeOnFilter.accepted);

      final second = await _bring(server, TakeOnRun(server, _ws), customersFile(3, sha: 'b', from: 7));
      expect(second.standing!.counts, const TakeOnCounts(rows: 3, accepted: 1, known: 2));
      final known = await server.allLines(_ws, second.standing!.batchId, filter: TakeOnFilter.known);
      expect(known.first.recordId, records.firstWhere((r) => r.key == 'C7').recordId);
      expect((await server.batches(_ws)).first.id, second.standing!.batchId, reason: 'the newest first');
    });

    test('one item in two places is two lines; a second opening is refused', () async {
      final server = InMemoryTakeOnRepository(openings: {('CHAIR', 'BAR')});
      final file = stock('s', [('CHAIR', 'MAIN'), ('CHAIR', 'BAR'), ('CHAIR', 'MAIN'), ('', 'MAIN')]);
      final done = await _bring(server, TakeOnRun(server, _ws), file);
      final rows = await server.allLines(_ws, done.standing!.batchId);
      expect(
        [for (final r in rows) (r.verdict, r.refusal?.field, r.refusal?.reason)],
        [
          (TakeOnVerdict.accepted, null, null),
          (TakeOnVerdict.refused, 'place', 'opening_exists'),
          (TakeOnVerdict.refused, 'item', 'repeated'),
          (TakeOnVerdict.refused, 'item', 'missing'),
        ],
      );
      expect(rows.first.keyValues(TakeOnKind.stock), {'item': 'CHAIR', 'place': 'MAIN'});
    });

    test('lines come page by page', () async {
      final server = InMemoryTakeOnRepository();
      final id = (await server.stage(_ws, customersFile(250), requestId: 'r')).batchId;
      final first = await server.lines(_ws, id);
      final last = await server.lines(_ws, id, after: 201);
      expect((first.rows.length, first.more, last.rows.length, last.more), (100, true, 50, false));
    });
  });

  test('a step goes on when the person leaves its page, and two files keep their own counts', () async {
    final wire = TakeOnWire();
    final container = ProviderContainer(overrides: [takeOnRepositoryProvider.overrideWithValue(wire)]);
    addTearDown(container.dispose);
    final hand = container.read(takeOnHandOverProvider);
    final ids = [
      await hand.handOver(_ws, customersFile(450)),
      await hand.handOver(_ws, customersFile(30, sha: 'b', from: 1000)),
    ];
    final batches = await wire.batches(_ws);
    final pages = [
      for (final id in ids) container.listen(takeOnRunProvider((workspaceId: _ws, batchId: id)), (_, _) {}),
    ];
    final running = [
      for (final id in ids)
        container
            .read(takeOnRunProvider((workspaceId: _ws, batchId: id)).notifier)
            .open(batches.firstWhere((b) => b.id == id)),
    ];
    await Future<void>.delayed(Duration.zero);
    pages.first.close();
    await Future.wait(running);
    expect(pages.last.read()!.standing!.counts, const TakeOnCounts(rows: 30, accepted: 29, refused: 1));
    expect((await wire.batches(_ws)).last.counts, const TakeOnCounts(rows: 450, accepted: 449, refused: 1));
  });
}
