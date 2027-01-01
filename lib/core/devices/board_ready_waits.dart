// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5127 -- how long this computer waits, once a board it wrote restarted, for each sign that it works: the board's own
// hello on its cable, where it stands with its installation, and the first screen of its use drawn (ready). Each wait is
// named on screen while it runs and ends in words when it runs out. They belong to the COMPUTER the board is plugged into
// (a slow board or a busy computer needs more), so they are kept on this device and edited in the same Waits sheet as
// the pairing waits (pairing_waits.dart) and the search limits (usb_recovery_waits.dart). With them, how many days the
// backup of a board that has not shown that it works is kept (board_backup.dart).
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show immutable;

import '../storage/prefs_stores.dart';
import '../trace/trace_logger.dart';

/// Which sign is waited for, with the range a person may choose from and its default, in seconds; and (#5127) how long
/// a backup left behind is kept.
enum ReadyWait {
  /// The board's hello after its restart: it starts, its USB comes up, this computer finds it again.
  hello(5, 900, 60),

  /// Where it stands with its installation: said as soon as its link runs.
  state(5, 900, 30),

  /// The first screen of its use drawn.
  ready(5, 900, 60),

  /// Days the backup of a board is kept that has not shown that it works (#5257; an install never finished too); in
  /// days, not seconds. A board that works has its backup deleted at once.
  backupDays(1, 90, 7);

  const ReadyWait(this.min, this.max, this.fallback);

  final int min, max, fallback;

  bool fits(String text) => switch (int.tryParse(text.trim())) {
    final n? => n >= min && n <= max,
    null => false,
  };
}

/// The three waits on this device.
@immutable
class ReadyWaits {
  ReadyWaits([Map<ReadyWait, int> values = const {}])
    : _values = {for (final w in ReadyWait.values) w: values[w] ?? w.fallback};

  final Map<ReadyWait, int> _values;

  int seconds(ReadyWait w) => _values[w]!;

  /// The wait for [w], [unit] being one second (shorter in tests).
  Duration of(ReadyWait w, {Duration unit = second}) => unit * seconds(w);

  /// The unit the waits are counted in.
  static const second = Duration(seconds: 1);

  /// How long a backup left behind is kept.
  Duration get backupRetention => Duration(days: seconds(ReadyWait.backupDays));

  /// The limits typed in [texts] that are not whole numbers within their range.
  static Set<ReadyWait> check(Map<ReadyWait, String> texts) => {
    for (final w in ReadyWait.values)
      if (!w.fits(texts[w] ?? '')) w,
  };

  /// The waits in [texts]; null when one does not fit.
  static ReadyWaits? parse(Map<ReadyWait, String> texts) => check(texts).isNotEmpty
      ? null
      : ReadyWaits({for (final w in ReadyWait.values) w: int.parse(texts[w]!.trim())});

  Map<String, Object?> toJson() => {for (final w in ReadyWait.values) w.name: seconds(w)};

  /// What was kept; a wait missing or out of range reads as its default.
  static ReadyWaits fromJson(Object? decoded) {
    if (decoded is! Map) return ReadyWaits();
    final r = JsonReader.of(decoded, context: 'board_ready_waits');
    return ReadyWaits({
      for (final w in ReadyWait.values)
        if (r.intOrNull(w.name) case final n? when n >= w.min && n <= w.max) w: n,
    });
  }

  @override
  bool operator ==(Object other) => other is ReadyWaits && ReadyWait.values.every((w) => other.seconds(w) == seconds(w));

  @override
  int get hashCode => Object.hashAll([for (final w in ReadyWait.values) seconds(w)]);
}

/// Where the waits are kept (the app's device storage; tests and the Demo keep them in memory).
abstract interface class ReadyWaitsStore {
  Future<ReadyWaits> read();

  Future<void> write(ReadyWaits waits);
}

class _SharedReadyWaitsStore implements ReadyWaitsStore {
  const _SharedReadyWaitsStore();

  static const _store = PrefsStringStore('board_ready_waits');

  @override
  Future<ReadyWaits> read() async {
    final raw = await _store.read();
    if (raw == null) return ReadyWaits();
    try {
      return ReadyWaits.fromJson(jsonDecode(raw));
    } on FormatException catch (e, st) {
      // a stored value that cannot be read is the defaults, never a failure the person must fix
      TraceLogger.instance.warn('devices', 'the ready waits kept cannot be read', error: e, stackTrace: st);
      return ReadyWaits();
    } on JsonShapeException catch (e, st) {
      TraceLogger.instance.warn('devices', 'the ready waits kept are of another shape', error: e, stackTrace: st);
      return ReadyWaits();
    }
  }

  @override
  Future<void> write(ReadyWaits waits) => _store.write(jsonEncode(waits.toJson()));
}

/// The waits kept in memory: the Demo's and the tests'.
class InMemoryReadyWaitsStore implements ReadyWaitsStore {
  InMemoryReadyWaitsStore([ReadyWaits? waits]) : _waits = waits ?? ReadyWaits();

  ReadyWaits _waits;

  @override
  Future<ReadyWaits> read() async => _waits;

  @override
  Future<void> write(ReadyWaits waits) async => _waits = waits;
}

/// The store; the app uses the device's, the Demo and the tests replace it.
final readyWaitsStoreProvider = Provider<ReadyWaitsStore>((ref) => const _SharedReadyWaitsStore());

/// This device's waits, read once and changed through its controller.
final readyWaitsProvider = AsyncNotifierProvider<_ReadyWaitsController, ReadyWaits>(
  _ReadyWaitsController.new,
  retry: (_, _) => null,
  name: 'readyWaitsProvider',
);

class _ReadyWaitsController extends AsyncNotifier<ReadyWaits> {
  @override
  Future<ReadyWaits> build() => ref.watch(readyWaitsStoreProvider).read();

  /// Keeps [waits] on the device and uses them from the next install on.
  Future<void> save(ReadyWaits waits) async {
    await ref.read(readyWaitsStoreProvider).write(waits);
    state = AsyncData(waits);
  }
}
