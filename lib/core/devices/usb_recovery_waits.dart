// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5125 -- how this computer looks again for a board it hosts on its cable once the board went away (the cable pulled,
// the computer asleep, the board restarted under another port, the app restarted): the first try comes soon, each next
// one later up to a longest pause, and the search ends after a while. A port opened while looking is given back when no
// board names itself on it in time. They belong to the COMPUTER (like the waits of pairing_waits.dart, beside which they
// are edited), and are kept apart from them: pairing waits bound what a person waits for, these a search in the
// background that nobody watches.
import 'dart:convert';
import 'dart:math' as math;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show immutable;

import '../storage/prefs_stores.dart';
import '../trace/trace_logger.dart';

/// Which limit of the search.
enum RecoveryWait {
  /// Seconds before the first try.
  first(1, 60, 2),

  /// The longest pause between two tries, in seconds; never shorter than the first.
  longest(5, 900, 60),

  /// Minutes after which the search ends; the board is then connected by hand.
  giveUp(1, 1440, 60),

  /// Seconds a port opened while looking waits for a board to name itself (a board names itself every five seconds).
  hello(6, 120, 12);

  const RecoveryWait(this.min, this.max, this.fallback);

  /// The range a person may choose from, and the value kept when nothing is.
  final int min, max, fallback;

  /// Whether [text] is a whole number within the range.
  bool fits(String text) => switch (int.tryParse(text.trim())) {
    final n? => n >= min && n <= max,
    null => false,
  };
}

/// What is wrong with a limit typed in.
enum RecoveryWaitProblem { outOfRange, shorterThanFirst }

/// The limits of the search on this device.
@immutable
class RecoveryWaits {
  RecoveryWaits([Map<RecoveryWait, int> values = const {}])
    : _values = {for (final w in RecoveryWait.values) w: values[w] ?? w.fallback};

  final Map<RecoveryWait, int> _values;

  int value(RecoveryWait w) => _values[w]!;

  /// The pause before try [attempt] (0 the first): the first pause, doubled each try, never longer than the longest.
  Duration pause(int attempt, {Duration unit = _second}) =>
      unit * math.min(value(RecoveryWait.first) * math.pow(2, math.min(attempt, 30)), value(RecoveryWait.longest));

  /// How long the search lasts.
  Duration giveUp({Duration unit = _second}) => unit * value(RecoveryWait.giveUp) * _secondsPerMinute;

  /// How long a port opened while looking waits for a board to name itself.
  Duration hello({Duration unit = _second}) => unit * value(RecoveryWait.hello);

  static const _second = Duration(seconds: 1);
  static const _secondsPerMinute = 60;

  /// What is wrong with [texts], by limit; empty when they can be kept.
  static Map<RecoveryWait, RecoveryWaitProblem> check(Map<RecoveryWait, String> texts) {
    final out = <RecoveryWait, RecoveryWaitProblem>{
      for (final w in RecoveryWait.values)
        if (!w.fits(texts[w] ?? '')) w: RecoveryWaitProblem.outOfRange,
    };
    if (out.isEmpty &&
        int.parse(texts[RecoveryWait.longest]!.trim()) < int.parse(texts[RecoveryWait.first]!.trim())) {
      out[RecoveryWait.longest] = RecoveryWaitProblem.shorterThanFirst;
    }
    return out;
  }

  /// The limits in [texts]; null when [check] finds a problem.
  static RecoveryWaits? parse(Map<RecoveryWait, String> texts) => check(texts).isNotEmpty
      ? null
      : RecoveryWaits({for (final w in RecoveryWait.values) w: int.parse(texts[w]!.trim())});

  Map<String, Object?> toJson() => {for (final w in RecoveryWait.values) w.name: value(w)};

  /// What was kept; a limit missing or out of range reads as its default, and a longest pause shorter than the first
  /// as the first.
  static RecoveryWaits fromJson(Object? decoded) {
    if (decoded is! Map) return RecoveryWaits();
    final r = JsonReader.of(decoded, context: 'usb_recovery_waits');
    final read = <RecoveryWait, int>{
      for (final w in RecoveryWait.values)
        if (r.intOrNull(w.name) case final n? when n >= w.min && n <= w.max) w: n,
    };
    final first = read[RecoveryWait.first] ?? RecoveryWait.first.fallback;
    if ((read[RecoveryWait.longest] ?? RecoveryWait.longest.fallback) < first) read[RecoveryWait.longest] = first;
    return RecoveryWaits(read);
  }

  @override
  bool operator ==(Object other) =>
      other is RecoveryWaits && RecoveryWait.values.every((w) => other.value(w) == value(w));

  @override
  int get hashCode => Object.hashAll([for (final w in RecoveryWait.values) value(w)]);
}

/// Where the limits are kept (the app's device storage; tests and the Demo keep them in memory).
abstract interface class RecoveryWaitsStore {
  Future<RecoveryWaits> read();

  Future<void> write(RecoveryWaits waits);
}

class _SharedRecoveryWaitsStore implements RecoveryWaitsStore {
  const _SharedRecoveryWaitsStore();

  static const _store = PrefsStringStore('usb_recovery_waits');

  @override
  Future<RecoveryWaits> read() async {
    final raw = await _store.read();
    if (raw == null) return RecoveryWaits();
    try {
      return RecoveryWaits.fromJson(jsonDecode(raw));
    } on FormatException catch (e, st) {
      // a stored value that cannot be read is the defaults, never a failure the person must fix
      TraceLogger.instance.warn('devices', 'the search limits kept cannot be read', error: e, stackTrace: st);
      return RecoveryWaits();
    } on JsonShapeException catch (e, st) {
      TraceLogger.instance.warn('devices', 'the search limits kept are of another shape', error: e, stackTrace: st);
      return RecoveryWaits();
    }
  }

  @override
  Future<void> write(RecoveryWaits waits) => _store.write(jsonEncode(waits.toJson()));
}

/// The limits kept in memory: the Demo's and the tests'.
class InMemoryRecoveryWaitsStore implements RecoveryWaitsStore {
  InMemoryRecoveryWaitsStore([RecoveryWaits? waits]) : _waits = waits ?? RecoveryWaits();

  RecoveryWaits _waits;

  @override
  Future<RecoveryWaits> read() async => _waits;

  @override
  Future<void> write(RecoveryWaits waits) async => _waits = waits;
}

/// The store; the app uses the device's, the Demo and the tests replace it.
final recoveryWaitsStoreProvider = Provider<RecoveryWaitsStore>((ref) => const _SharedRecoveryWaitsStore());

/// This device's limits, read once and changed through its controller.
final recoveryWaitsProvider = AsyncNotifierProvider<_RecoveryWaitsController, RecoveryWaits>(
  _RecoveryWaitsController.new,
  retry: (_, _) => null,
  name: 'recoveryWaitsProvider',
);

class _RecoveryWaitsController extends AsyncNotifier<RecoveryWaits> {
  @override
  Future<RecoveryWaits> build() => ref.watch(recoveryWaitsStoreProvider).read();

  /// Keeps [waits] on the device and uses them from the next try on.
  Future<void> save(RecoveryWaits waits) async {
    await ref.read(recoveryWaitsStoreProvider).write(waits);
    state = AsyncData(waits);
  }
}
