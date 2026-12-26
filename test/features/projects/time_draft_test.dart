// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timer of a member on this device: how long it took and on which day, one timer at a time, two windows of the app on
// one account, another account on the device, and a device that cannot keep or read what it holds.
import 'package:deskilo/core/backend/auth_secret_store.dart';
import 'package:deskilo/core/storage/device_store.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/core/time/workspace_calendar.dart';
import 'package:deskilo/features/projects/application/time_draft_keeper.dart';
import 'package:deskilo/features/projects/data/time_draft_store.dart';
import 'package:deskilo/features/projects/domain/time_draft.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../../helpers/offline_store_faults.dart';

/// The secure storage of one device: it answers later, as a browser's does, so another window can act in between.
class _Secrets implements AuthSecretStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async {
    await Future<void>.delayed(Duration.zero);
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  late WorkspaceCalendar paris;
  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = WorkspaceCalendar(
      timezone: 'Europe/Paris',
      openWeekdays: const [1, 2, 3, 4, 5],
      workHours: WorkHours.defaults,
      closures: const [],
    );
  });

  /// The moment it is [hour]:[minute] on a day of 2026 in Paris.
  DateTime at(int month, int day, int hour, int minute) => paris.at(2026, month, day, hour, minute).toUtc();

  group('how long it took', () {
    /// One draft from [start] to [stop].
    TimeDraft one(DateTime start, DateTime stop) => const TimeDrafts().start('a', start).stop(stop).unsaved.single;

    test('started 23:40, stopped 00:25, one draft of 45 minutes on the day of the start', () {
      final drafts = const TimeDrafts().start('a', at(12, 28, 23, 40)).stop(at(12, 29, 0, 25));
      expect(drafts.running, isNull);
      final span = drafts.unsaved.single.span(paris);
      expect(span.minutes, 45);
      expect(span.day, '2026-12-28');
      expect(span.at, at(12, 28, 23, 40));
    });

    test('the night the clocks go forward 01:30 to 03:30 is one hour', () {
      final span = one(at(3, 29, 1, 30), at(3, 29, 3, 30)).span(paris);
      expect((span.day, span.minutes), ('2026-03-29', 60));
    });

    test('the night the clocks go back 01:30 to 03:30 is three hours', () {
      final span = one(at(10, 25, 1, 30), at(10, 25, 3, 30)).span(paris);
      expect((span.day, span.minutes), ('2026-10-25', 180));
    });

    test('whole minutes, rounded to the nearest, never less than one', () {
      final start = at(12, 28, 9, 0);
      int minutes(int seconds) => one(start, start.add(Duration(seconds: seconds))).minutes;
      expect([0, 20, 89, 90, 149, 150].map(minutes), [1, 1, 1, 2, 2, 3]);
    });

    test('a clock set back while it ran gives one minute and asks for the length', () {
      final draft = one(at(12, 28, 10, 0), at(12, 28, 9, 0));
      expect(draft.minutes, 1);
      expect(draft.lengthUnknown, isTrue);
      expect(one(at(12, 28, 9, 0), at(12, 28, 10, 0)).lengthUnknown, isFalse);
      expect(const TimeDrafts().start('a', at(12, 28, 10, 0)).running!.ranFor(at(12, 28, 9, 0)), Duration.zero);
    });
  });

  group('one timer', () {
    final nine = DateTime.utc(2026, 12, 28, 9), ten = DateTime.utc(2026, 12, 28, 10);

    test('Start while one runs stops the first at that moment, and both are there', () {
      final drafts = const TimeDrafts().start('a', nine, project: 'p1', label: 'Sketch').start('b', ten);
      expect(drafts.running!.id, 'b');
      final first = drafts.unsaved.single;
      expect((first.id, first.project, first.label, first.minutes), ('a', 'p1', 'Sketch', 60));
    });

    test('Stop while nothing runs changes nothing', () {
      const none = TimeDrafts();
      expect(none.stop(nine).unsaved, isEmpty);
    });

    test('what is said of it while it runs stays after Stop; words of a refusal go with a new change', () {
      final drafts = const TimeDrafts().start('a', nine).describe('a', project: 'p1', label: ' Sketch ').stop(ten);
      final refused = drafts.refused('a', 'The project is closed.');
      expect((refused.unsaved.single.project, refused.unsaved.single.label), ('p1', 'Sketch'));
      expect(refused.unsaved.single.refusal, 'The project is closed.');
      expect(refused.describe('a', project: null, label: '').unsaved.single.refusal, isNull);
    });

    test('a draft whose time the server has goes, the one that runs and the others stay', () {
      final drafts = const TimeDrafts().start('a', nine).start('b', ten).start('c', ten);
      final left = drafts.without({'a', 'x'});
      expect(left.unsaved.map((d) => d.id), ['b']);
      expect(left.running!.id, 'c');
      expect(identical(left.without({'x'}), left), isTrue, reason: 'nothing to write where nothing went');
    });
  });

  group('on the device', () {
    final nine = DateTime.utc(2026, 12, 28, 9), eleven = DateTime.utc(2026, 12, 28, 11);
    late FaultyOfflineStore store;
    setUp(() => store = FaultyOfflineStore());

    test('the app was closed for two hours while it ran: the two hours count', () async {
      final before = TimeDraftKeeper(store);
      await before.change(await before.read(), (d) => d.start('a', nine, project: 'p1'));

      final after = TimeDraftKeeper(store);
      final found = await after.read();
      expect(found.drafts.running!.ranFor(eleven), const Duration(hours: 2));
      final stopped = await after.change(found, (d) => d.stop(eleven));
      expect(stopped.kept.drafts.unsaved.single.minutes, 120);
      expect((await after.read()).drafts.unsaved.single.project, 'p1');
    });

    test('two windows: the later one reads again, no draft is lost and none is doubled', () async {
      final a = TimeDraftKeeper(store), b = TimeDraftKeeper(store);
      final seenByA = await a.read(), seenByB = await b.read();
      expect((await a.change(seenByA, (d) => d.start('a', nine))).done, isTrue);

      final late = await b.change(seenByB, (d) => d.start('b', nine));
      expect(late.done, isFalse);
      expect(late.kept.drafts.running!.id, 'a', reason: 'it shows what is there');
      expect((await a.read()).drafts.unsaved, isEmpty);

      // now that it has seen it, its Start is a Start while one runs
      expect((await b.change(late.kept, (d) => d.start('b', eleven))).done, isTrue);
      final all = (await a.read()).drafts;
      expect((all.running!.id, all.unsaved.single.id), ('b', 'a'));
    });

    test('what the server has goes from the newest state, whatever another window wrote meanwhile', () async {
      final a = TimeDraftKeeper(store), b = TimeDraftKeeper(store);
      await a.update((d) => d.start('a', nine).stop(eleven));
      await Future.wait([
        a.update((d) => d.without({'a'})),
        b.update((d) => d.start('b', eleven)),
      ]);
      final left = (await a.read()).drafts;
      expect((left.running?.id, left.unsaved.length), ('b', 0));
    });

    test('a device that cannot write says so and nothing runs', () async {
      final keeper = TimeDraftKeeper(store);
      store.writeFaults.add(OfflineWriteFault.beforeCommit);
      final seen = await keeper.read();
      await expectLater(keeper.change(seen, (d) => d.start('a', nine)), throwsA(isA<TimeDraftsNotKept>()));
      expect((await keeper.read()).drafts.running, isNull);
      expect((await keeper.change(seen, (d) => d.start('a', nine))).done, isTrue, reason: 'the same press again');
    });

    test('a write that landed although its answer was lost counts as written', () async {
      final keeper = TimeDraftKeeper(store);
      store.writeFaults.add(OfflineWriteFault.afterCommit);
      final started = await keeper.change(await keeper.read(), (d) => d.start('a', nine));
      expect((started.done, started.kept.drafts.running!.id), (true, 'a'));
    });

    test('a storage that does not answer is no empty timer', () async {
      store.readFails = true;
      await expectLater(TimeDraftKeeper(store).read(), throwsA(isA<TimeDraftsUnavailable>()));
    });

    for (final (name, text) in [
      ('no text of ours', 'not ours'),
      ('of a later version', '{"v":2,"drafts":[]}'),
      ('with one draft twice', '{"v":1,"drafts":[${_draft('a')},${_draft('a')}]}'),
      (
        'with two that run',
        '{"v":1,"drafts":[{"id":"a","start":"2026-12-28T09:00:00Z"},{"id":"b","start":"2026-12-28T09:00:00Z"}]}',
      ),
      ('with a start that is no moment', '{"v":1,"drafts":[{"id":"a","start":"soon"}]}'),
    ]) {
      test('a state $name is not written over; beginning again is a decision', () async {
        store.text = text;
        final keeper = TimeDraftKeeper(store);
        final unreadable = await keeper.read().then<Object>((r) => r, onError: (Object e) => e);
        expect(unreadable, isA<TimeDraftsUnreadable>());
        await expectLater(keeper.update((d) => d.start('a', nine)), throwsA(isA<TimeDraftsUnreadable>()));
        expect(store.text, text);

        await keeper.beginAgain(unreadable as TimeDraftsUnreadable);
        expect((await keeper.read()).drafts.running, isNull);
      });
    }

    test('beginning again takes out what was refused to be read, never what another window wrote since', () async {
      store.text = 'not ours';
      final keeper = TimeDraftKeeper(store);
      final unreadable = await keeper.read().then<Object>((r) => r, onError: (Object e) => e) as TimeDraftsUnreadable;
      final other = TimeDraftKeeper(store);
      await other.beginAgain(unreadable);
      await other.update((d) => d.start('b', nine));
      expect((await keeper.beginAgain(unreadable)).drafts.running!.id, 'b');
    });
  });

  group('whose they are', () {
    final nine = DateTime.utc(2026, 12, 28, 9);

    /// The keeper of [account] in [workspace] on [server], over the storage of one device.
    TimeDraftKeeper keeperOf(
      _Secrets device,
      String account, {
      String server = 'one.example',
      String workspace = 'w1',
    }) => TimeDraftKeeper(timeDraftStore(device, server: server, workspace: workspace, account: account));

    test('another account reads nothing of them; the first finds them again', () async {
      final device = _Secrets();
      await keeperOf(device, 'ana').update((d) => d.start('a', nine, label: 'Sketch'));

      for (final other in [
        keeperOf(device, 'ben'),
        keeperOf(device, 'ana', server: 'two.example'),
        keeperOf(device, 'ana', workspace: 'w2'),
      ]) {
        final seen = await other.read();
        expect((seen.raw, seen.drafts.running), (null, null));
        await other.update((d) => d.start('b', nine));
      }
      expect((await keeperOf(device, 'ana').read()).drafts.running!.label, 'Sketch');
    });

    test('the drafts of an account that left the business go, and only those', () async {
      final device = _Secrets();
      await keeperOf(device, 'ana').update((d) => d.start('a', nine));
      await keeperOf(device, 'ben').update((d) => d.start('b', nine));
      await timeDraftStore(device, server: 'one.example', workspace: 'w1', account: 'ana').wipe();
      expect(device.values.keys, hasLength(1));
      expect((await keeperOf(device, 'ben').read()).drafts.running!.id, 'b');
    });

    test('two windows that press Start at once leave one timer', () async {
      final device = _Secrets();
      // two browser tabs: each has its own turns, the browser's lock is the one thing they share
      final shared = _SharedLock();
      TimeDraftKeeper window() =>
          TimeDraftKeeper(SecureDeviceStore(device, entry: 'ana', group: 'ana', lock: shared.run, turns: {}));
      final a = window(), b = window();
      final seen = (await a.read(), await b.read());
      final done = await Future.wait([
        a.change(seen.$1, (d) => d.start('a', nine)),
        b.change(seen.$2, (d) => d.start('b', nine)),
      ]);
      expect(done.where((r) => r.done), hasLength(1));
      final kept = (await a.read()).drafts;
      expect((kept.running!.id, kept.unsaved.length), (done.first.done ? 'a' : 'b', 0));
      expect(done.map((r) => r.kept.drafts.running!.id).toSet(), {kept.running!.id});
    });
  });
}

/// A finished draft as the device keeps it.
String _draft(String id) => '{"id":"$id","start":"2026-12-28T09:00:00Z","stop":"2026-12-28T10:00:00Z"}';

/// The browser's lock, which two windows of the app share.
class _SharedLock {
  Future<void> _last = Future.value();

  /// Runs [step] once every step before it is over.
  Future<T> run<T>(String name, Future<T> Function() step) {
    final mine = _last.then((_) => step());
    _last = mine.then((_) {}, onError: (_) {});
    return mine;
  }
}
