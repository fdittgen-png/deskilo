// SPDX-License-Identifier: AGPL-3.0-or-later
// test-inventory: pure rules -- a file is taken back to its last line, stops at a record in use and goes on where the
// server stands
import 'package:deskilo/features/take_on/application/take_on_hand_over.dart';
import 'package:deskilo/features/take_on/application/take_on_run.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_failure.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_in_use.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/domain/take_on_repository.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'take_on_wire.dart';

const _ws = 'ws';

/// Hands [file] over, begins [run] with it and adds its lines.
Future<TakeOnProgress> _add(TakeOnWire server, TakeOnRun run, TakeOnFile file) async {
  final id = await TakeOnHandOver(server).handOver(_ws, file);
  await run.open((await server.batches(_ws)).firstWhere((b) => b.id == id));
  final added = await run.add();
  server.calls.clear();
  return added;
}

/// A server that answers an undo with what it was given, one after the other.
class _Told implements TakeOnRepository {
  _Told(this.answers);

  final List<TakeOnTakenBack> answers;

  @override
  Future<TakeOnTakenBack> undo(String workspaceId, String batchId) async => answers.removeAt(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late KeptRecords records;

  setUp(() => records = KeptRecords());

  test('a record in use keeps the whole file, and without it all come back in three calls', () async {
    final wire = TakeOnWire(records: records);
    final told = <(TakeOnStep, int, int)>[];
    final run = TakeOnRun(wire, _ws, onChange: (p) => told.add((p.step, p.done, p.all)));
    await _add(wire, run, suppliersFile(450));
    records.used['S431'] = {TakeOnUse.purchase};

    final kept = await run.takeBack();
    expect((kept.step, kept.working, kept.failure), (TakeOnStep.added, false, null), reason: 'it stands as before');
    final way = kept.inUse!;
    final named = way.records.single;
    expect((way.count, named.line, named.key, named.recordId), (1, 432, 'S431', records.ids['S431']));
    expect(named.usedBy, {TakeOnUse.purchase});
    expect((records.takenBack.length, records.standing.length), (0, 450));
    expect((await wire.batches(_ws)).single.state, TakeOnState.applied);

    records.used.clear();
    wire.calls.clear();
    told.clear();
    final back = await run.takeBack();
    expect(wire.calls, ['undo', 'undo', 'undo']);
    expect((back.step, back.done, back.all), (TakeOnStep.takenBack, 450, 450));
    expect((back.inUse, back.failure), (null, null));
    expect(records.standing, isEmpty);
    expect(
      told.toSet(),
      containsAll([
        for (final done in const [0, 200, 400]) (TakeOnStep.takingBack, done, 450),
      ]),
    );

    await run.takeBack();
    expect(wire.calls, hasLength(3), reason: 'nothing is left, nothing to ask');
  });

  for (final answerOnly in [true, false]) {
    test(
      'the connection is lost after the first 200 and no line is taken back twice: ${answerOnly ? 'only the answer' : 'the call'}',
      () async {
        final wire = TakeOnWire(answerOnly: answerOnly, records: records);
        final run = TakeOnRun(wire, _ws);
        await _add(wire, run, suppliersFile(450));
        wire.losesAt = {2};

        final stopped = await run.takeBack();
        expect(stopped.failure, isA<TakeOnNotReached>());
        expect((stopped.step, stopped.working, stopped.done, stopped.all), (TakeOnStep.takingBack, false, 200, 450));
        expect(records.takenBack, hasLength(answerOnly ? 400 : 200));

        final back = await run.takeBack();
        expect((back.step, back.done, back.failure), (TakeOnStep.takenBack, 450, null));
        expect((records.takenBack.length, records.takenBack.toSet().length), (450, 450));
      },
    );
  }

  test(
    'a use that appears between two calls stops it: what is back stays back, and what is in the way is named',
    () async {
      final wire = TakeOnWire(records: records);
      var appears = true;
      final run = TakeOnRun(
        wire,
        _ws,
        onChange: (p) {
          if (appears && p.step == TakeOnStep.takingBack && p.done == 200) records.used['S300'] = {TakeOnUse.purchase};
        },
      );
      await _add(wire, run, suppliersFile(450));

      final stopped = await run.takeBack();
      expect((stopped.step, stopped.done, stopped.all), (TakeOnStep.takingBack, 200, 450));
      expect((stopped.inUse!.records.single.key, stopped.failure), ('S300', null));
      expect(stopped.standing!.state, TakeOnState.applying);
      expect(records.standing, hasLength(250));

      // asked again while the use is there, it says the same; without the use it goes on
      appears = false;
      final still = await run.takeBack();
      expect((still.step, still.done, still.all, still.inUse!.count), (TakeOnStep.takingBack, 200, 450, 1));
      expect(records.takenBack, hasLength(200));
      records.used.clear();
      final back = await run.takeBack();
      expect((back.step, back.done, back.inUse), (TakeOnStep.takenBack, 450, null));
      expect((records.takenBack.length, records.takenBack.toSet().length), (450, 450));
    },
  );

  test('after it the same file is a new bringing, and so is a corrected one: the same records stand again', () async {
    final wire = TakeOnWire(records: records);
    await _add(wire, TakeOnRun(wire, _ws), suppliersFile(210));
    final first = {...records.ids};
    for (final sha in ['s', 't']) {
      final before = (await wire.batches(_ws)).firstWhere((b) => b.state == TakeOnState.applied);
      final undoing = TakeOnRun(wire, _ws);
      await undoing.open(before);
      await undoing.takeBack();
      expect(records.standing, isEmpty);

      final again = await _add(wire, TakeOnRun(wire, _ws), suppliersFile(210, sha: sha));
      expect((again.step, again.done, again.standing!.batchId == before.id), (TakeOnStep.added, 210, sha == 's'));
      expect(records.ids, first);
      expect(records.standing, first.values.toSet());
    }
  });

  test('a line of another file that knew the record is open again', () async {
    final wire = TakeOnWire(records: records);
    final first = TakeOnRun(wire, _ws);
    await _add(wire, first, suppliersFile(3));
    final second = await _add(wire, TakeOnRun(wire, _ws), suppliersFile(5, sha: 't'));
    expect(second.standing!.counts, const TakeOnCounts(rows: 5, accepted: 2, known: 3));
    await first.takeBack();
    final other = (await wire.batches(_ws)).firstWhere((b) => b.id == second.standing!.batchId);
    expect((other.state, other.counts.open), (TakeOnState.applying, 3));

    // the lines that were open before are not counted as taken back, also when the answer to their check was lost
    final run = TakeOnRun(wire, _ws);
    wire.losesAt = {wire.calls.length + 1};
    await run.open(other);
    final back = await run.takeBack();
    expect((back.step, back.done, back.all), (TakeOnStep.takenBack, 2, 2));
  });

  test('after the app was closed a run of its own says how far it came and goes on when the person says so', () async {
    final wire = TakeOnWire(records: records);
    final early = TakeOnRun(wire, _ws);
    await _add(wire, early, suppliersFile(450));
    wire.losesAt = {2};
    await early.takeBack();

    final later = TakeOnRun(wire, _ws);
    wire.calls.clear();
    final opened = await later.open((await wire.batches(_ws)).single);
    expect((opened.step, opened.done, opened.all), (TakeOnStep.takingBack, 400, 450));
    expect(wire.calls, isEmpty);
    wire.losesAt = {};
    final back = await later.takeBack();
    expect((back.step, back.done, back.all), (TakeOnStep.takenBack, 450, 450));
    expect(records.takenBack, hasLength(450));
  });

  test('taking back waits for the adding of the same file, and never runs twice', () async {
    final wire = TakeOnWire(records: records);
    final run = TakeOnRun(wire, _ws);
    await TakeOnHandOver(wire).handOver(_ws, suppliersFile(250));
    final batch = (await wire.batches(_ws)).single;
    await Future.wait([run.open(batch), run.add(), run.takeBack(), run.takeBack()]);
    expect(wire.most, 1);
    expect(wire.calls, ['stage', 'check', 'check', 'apply', 'apply', 'undo', 'undo']);
    expect((run.progress.step, records.takenBack.length), (TakeOnStep.takenBack, 250));
  });

  test('a file nothing was written of has nothing to take back', () async {
    final wire = TakeOnWire(records: records);
    final run = TakeOnRun(wire, _ws);
    final id = await TakeOnHandOver(wire).handOver(_ws, suppliersFile(3));
    await run.open((await wire.batches(_ws)).firstWhere((b) => b.id == id));
    final refused = await run.takeBack();
    expect(refused.failure, isA<TakeOnRefused>().having((f) => f.why, 'why', TakeOnRefusal.batchNothingWritten));
    expect((await wire.batches(_ws)).single.state, TakeOnState.staged);
  });

  test('a server that never finishes is not asked for ever', () async {
    const standing = TakeOnStanding(
      batchId: 'b',
      kind: TakeOnKind.suppliers,
      fileName: 's.xlsx',
      state: TakeOnState.undoing,
      counts: TakeOnCounts(rows: 450, accepted: 250),
      left: 200,
      toWrite: 0,
      written: 250,
    );
    final server = _Told([for (var i = 0; i < 3; i++) (standing: standing, inUse: null)]);
    final run = TakeOnRun(server, _ws);
    await run.open(
      TakeOnBatch(
        id: 'b',
        kind: TakeOnKind.suppliers,
        fileName: 's.xlsx',
        state: TakeOnState.undoing,
        counts: standing.counts,
        broughtAt: DateTime(2026),
      ),
    );
    final stopped = await run.takeBack();
    expect(stopped.failure, isA<TakeOnNeverDone>().having((f) => f.open, 'open', 250));
    expect(server.answers, hasLength(1));
  });

  test('it goes on to its end when the person leaves the page', () async {
    final wire = TakeOnWire(records: records);
    final container = ProviderContainer(overrides: [takeOnRepositoryProvider.overrideWithValue(wire)]);
    addTearDown(container.dispose);
    await _add(wire, TakeOnRun(wire, _ws), suppliersFile(450));
    final batch = (await wire.batches(_ws)).single;
    final file = takeOnRunProvider((workspaceId: _ws, batchId: batch.id));
    final page = container.listen(file, (_, _) {});
    await container.read(file.notifier).open(batch);
    final taking = container.read(file.notifier).takeBack();
    await Future<void>.delayed(Duration.zero);
    page.close();
    await taking;
    expect((await wire.batches(_ws)).single.state, TakeOnState.undone);
  });
}
