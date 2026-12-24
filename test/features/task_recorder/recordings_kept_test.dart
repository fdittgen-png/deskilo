// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reading deletes nothing (R21), and in a browser a step is written once
// (R22): the recordings of an account stay until their own date is past or
// their owner deletes them.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/task_recorder/data/recorder_log_backends.dart';
import 'package:deskilo/features/task_recorder/data/recorder_store.dart';
import 'package:deskilo/features/task_recorder/providers/recorder_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/memory_recorder_log_backend.dart';
import '../../helpers/mock_providers.dart';
import 'fixtures/recording_fixtures.dart';

const _id = '0123456789abcdef0123456789abcdef';
const _other = 'fedcba9876543210fedcba9876543210';

/// The storage of a device that cannot read one of its files just now, or
/// cannot delete it.
class _SickBackend extends MemoryRecorderLogBackend {
  String? unreadableKey;
  String? undeletableKey;

  @override
  Future<String?> read(String key) async {
    if (key == unreadableKey) throw StateError('file busy');
    return super.read(key);
  }

  @override
  Future<void> delete(String key) async {
    if (key == undeletableKey) throw StateError('file locked');
    return super.delete(key);
  }
}

/// Counts what a browser is asked to write for one more step.
class _CountedPrefs extends Fake implements SharedPreferences {
  _CountedPrefs(this._inner);

  final SharedPreferences _inner;
  final List<int> written = [];

  @override
  Future<bool> setString(String key, String value) {
    written.add(value.length);
    return _inner.setString(key, value);
  }

  @override
  Set<String> getKeys() => _inner.getKeys();

  @override
  String? getString(String key) => _inner.getString(key);

  @override
  bool containsKey(String key) => _inner.containsKey(key);

  @override
  Future<bool> remove(String key) => _inner.remove(key);

  @override
  Future<void> reload() => _inner.reload();
}

void main() {
  String key(String id) => 'tr1.$canaryNamespace.$id';
  String head(String id, DateTime created) => jsonEncode({
    't': 'h', 'v': 1, 'id': id, 'created': created.millisecondsSinceEpoch,
    'scope': 'x', 'contract': 1, 'platform': 'web', 'prerequisites': <Object>[],
  });
  /// A whole recording without a step, made on [created].
  String log(String id, DateTime created) =>
      '${head(id, created)}\n{"t":"g","seg":{"index":0,"start_ms":0}}\n';
  RecorderStore storeOn(RecorderLogBackend backend) => RecorderStore(
    backend: backend,
    namespace: canaryNamespace,
    clock: FixedClock(DateTime.utc(2026, 12, 23)),
  );

  group('R21 reading deletes nothing', () {
    test('the list of recordings leaves an old and an unreadable one', () async {
      final backend = MemoryRecorderLogBackend();
      await backend.append(key(_id), log(_id, DateTime.utc(2026, 8)));
      await backend.append(key(_other), 'not a recording\n');
      final container = ProviderContainer(
        overrides: [recorderStoreProvider.overrideWithValue(storeOn(backend))],
      );
      addTearDown(container.dispose);
      final listed = await container.read(myRecordingsProvider.future);
      expect(listed, hasLength(2));
      expect(backend.logs, hasLength(2));
    });

    test('a file that cannot be read just now is not taken for an old one',
        () async {
      final backend = _SickBackend()..unreadableKey = key(_id);
      await backend.append(
          key(_id), log(_id, DateTime.utc(2026, 12, 20)));
      expect(await storeOn(backend).purgeExpired(), 0);
      expect(backend.logs, contains(key(_id)));
    });

    test('one without a readable date stays, and its owner deletes it',
        () async {
      final backend = MemoryRecorderLogBackend();
      await backend.append(key(_id), 'not a recording\n');
      final store = storeOn(backend);
      expect(await store.purgeExpired(), 0);
      expect((await store.list()).single.status, StoredStatus.unreadable);
      await store.delete(_id);
      expect(backend.logs, isEmpty);
    });

    test('an old one whose content cannot be read stays as well', () async {
      final backend = MemoryRecorderLogBackend();
      await backend.append(
        key(_id),
        '${head(_id, DateTime.utc(2026, 8))}\n{"t":"s","step":{"no":"step"}}\n',
      );
      final store = storeOn(backend);
      expect((await store.list()).single.status, StoredStatus.unreadable);
      expect(await store.purgeExpired(), 0);
      expect(backend.logs, hasLength(1));
    });

    test('one that cannot be deleted does not keep the others', () async {
      final backend = _SickBackend()..undeletableKey = key(_id);
      for (final id in [_id, _other]) {
        await backend.append(key(id), log(id, DateTime.utc(2026, 8)));
      }
      expect(await storeOn(backend).purgeExpired(), 1);
      expect(backend.logs.keys, [key(_id)]);
    });

    test('expired ones go once after the start of the app', () async {
      final backend = MemoryRecorderLogBackend();
      await backend.append(key(_id), log(_id, DateTime.utc(2026, 8)));
      final container = ProviderContainer(
        overrides: [recorderStoreProvider.overrideWithValue(storeOn(backend))],
      );
      addTearDown(container.dispose);
      expect(await container.read(expiredRecordingsGoneProvider.future), 1);
      expect(backend.logs, isEmpty);
      await backend.append(key(_id), log(_id, DateTime.utc(2026, 8)));
      expect(await container.read(expiredRecordingsGoneProvider.future), 1);
      expect(backend.logs, hasLength(1), reason: 'once for each start');
    });
  });

  testWidgets('R21 the start of the app takes the expired ones away', (
    tester,
  ) async {
    final backend = MemoryRecorderLogBackend();
    await backend.append(key(_id), log(_id, DateTime.utc(2026, 8)));
    await backend.append(key(_other), 'not a recording\n');
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(
            workspace: FakeWorkspaceRepository.withWorkspace(),
          ),
          recorderStoreProvider.overrideWithValue(storeOn(backend)),
        ],
        child: const DeskiloApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(backend.logs.keys, [key(_other)]);
  });

  group('R22 a browser writes each step once', () {
    late SharedPreferences prefs;
    late _CountedPrefs counted;
    late PrefsRecorderLogBackend backend;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      counted = _CountedPrefs(prefs);
      backend = PrefsRecorderLogBackend(prefs: Future.value(counted));
    });

    test('the tenth step writes no more than the first', () async {
      for (var i = 0; i < 10; i++) {
        await backend.append(key(_id), 'step $i\n');
      }
      expect(counted.written, everyElement(7));
      expect(await backend.read(key(_id)),
          [for (var i = 0; i < 10; i++) 'step $i\n'].join());
      expect(await backend.keys('tr1.$canaryNamespace.'), [key(_id)]);
    });

    test('the old form still reads, and goes on under new keys', () async {
      await prefs.setString('task_recorder.${key(_id)}', 'a\nb\n');
      expect(await backend.read(key(_id)), 'a\nb\n');
      await backend.append(key(_id), 'c\n');
      expect(prefs.getString('task_recorder.${key(_id)}'), 'a\nb\n');
      expect(await backend.read(key(_id)), 'a\nb\nc\n');
    });

    test('a page opened again goes on after the last step', () async {
      await backend.append(key(_id), 'a\n');
      await backend.append(key(_id), 'b\n');
      final again = PrefsRecorderLogBackend(prefs: Future.value(prefs));
      await again.append(key(_id), 'c\n');
      expect(await again.read(key(_id)), 'a\nb\nc\n');
    });

    test('after a missing step nothing later is read as if it followed',
        () async {
      for (final line in ['a\n', 'b\n', 'c\n', 'd\n']) {
        await backend.append(key(_id), line);
      }
      final parts = prefs.getKeys().toList()..sort();
      await prefs.remove(parts[2]);
      expect(await backend.read(key(_id)), 'a\nb\n');
    });

    test('deleting takes every step, and only of this recording', () async {
      for (final id in [_id, _other]) {
        await backend.append(key(id), 'a\n');
        await backend.append(key(id), 'b\n');
      }
      await backend.delete(key(_id));
      expect(await backend.read(key(_id)), isNull);
      expect(prefs.getKeys(), hasLength(2));
      expect(await backend.read(key(_other)), 'a\nb\n');
    });

    /// Another tab of the browser: the same stored values, its own copy of
    /// them in memory.
    Future<({SharedPreferences prefs, PrefsRecorderLogBackend backend})>
    otherTab() async {
      SharedPreferences.resetStatic();
      final own = await SharedPreferences.getInstance();
      return (
        prefs: own,
        backend: PrefsRecorderLogBackend(prefs: Future.value(own)),
      );
    }

    /// What the browser holds now, whatever a tab remembers.
    Future<Set<String>> stored() async => (await otherTab()).prefs.getKeys();

    test('deleting takes what another tab wrote in the meantime', () async {
      await backend.append(key(_id), 'a\n');
      final tab = await otherTab();
      await tab.backend.append(key(_id), 'b\n');
      await backend.delete(key(_id));
      expect(await stored(), isEmpty);
    });

    test('replacing takes what another tab wrote in the meantime', () async {
      await backend.append(key(_id), 'a\n');
      final tab = await otherTab();
      await tab.backend.append(key(_id), 'b\n');
      await backend.replace(key(_id), 'new\n');
      final after = await otherTab();
      expect(await after.backend.read(key(_id)), 'new\n');
      expect(await stored(), hasLength(1));
    });

    test('the start takes parts whose recording is gone, and no others',
        () async {
      await backend.append(key(_id), log(_id, DateTime.utc(2026, 12, 20)));
      await backend.append(key(_other), 'not a recording\n');
      await backend.append(key(_other), 'nor this\n');
      final tab = await otherTab();
      await backend.delete(key(_id));
      // The other tab still believes in the recording and writes on.
      await tab.backend.append(key(_id), 'late\n');
      expect(await stored(), hasLength(3));
      expect(await storeOn(backend).purgeExpired(), 0);
      expect(await stored(), {
        'task_recorder.${key(_other)}',
        'task_recorder.${key(_other)}/1',
      });
    });

    test('a replaced value stands alone', () async {
      await backend.append(key(_id), 'a\n');
      await backend.append(key(_id), 'b\n');
      await backend.replace(key(_id), 'new\n');
      expect(await backend.read(key(_id)), 'new\n');
      expect(prefs.getKeys(), hasLength(1));
    });
  });
}
