// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5124 -- how long this computer waits, while it connects a board on its cable: for the board's answer to its
// challenge, for the installation to answer, and for the board to take the code it was given. They belong to the
// COMPUTER the board is plugged into (a slow cable or network needs more), so they are kept on this device with a UI
// point in Settings › Devices, beside the boards on its cables.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, JsonShapeException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:meta/meta.dart' show immutable;

import '../storage/prefs_stores.dart';
import '../trace/trace_logger.dart';

/// Which wait.
enum PairingWait { handshake, reach, claim }

/// The three waits on this device, in seconds.
@immutable
class PairingWaits {
  const PairingWaits({
    this.handshakeSeconds = defaultHandshakeSeconds,
    this.reachSeconds = defaultReachSeconds,
    this.claimSeconds = defaultClaimSeconds,
  });

  /// The defaults: the board answers its challenge within a few of its reads; a connection opens within seconds; a
  /// board asks for its code every five seconds, so two minutes leave it many tries.
  static const defaultHandshakeSeconds = 10;
  static const defaultReachSeconds = 10;
  static const defaultClaimSeconds = 120;

  /// How often the business's boards are read while a board takes its code: a board asks for its code every five
  /// seconds, so a read every three sees it soon after.
  static const claimPoll = Duration(seconds: 3);

  /// The range a person may choose from, for every wait.
  static const minSeconds = 3;
  static const maxSeconds = 900;

  final int handshakeSeconds, reachSeconds, claimSeconds;

  Duration get handshake => Duration(seconds: handshakeSeconds);
  Duration get reach => Duration(seconds: reachSeconds);
  Duration get claim => Duration(seconds: claimSeconds);

  int seconds(PairingWait w) => switch (w) {
    PairingWait.handshake => handshakeSeconds,
    PairingWait.reach => reachSeconds,
    PairingWait.claim => claimSeconds,
  };

  /// Whether [text] is a whole number of seconds within the range.
  static bool fits(String text) => switch (int.tryParse(text.trim())) {
    final n? => n >= minSeconds && n <= maxSeconds,
    null => false,
  };

  /// The waits with [values] taken in; null when one of them is not a whole number of seconds within the range.
  static PairingWaits? parse(Map<PairingWait, String> values) {
    final read = <PairingWait, int>{};
    for (final w in PairingWait.values) {
      final text = values[w] ?? '';
      if (!fits(text)) return null;
      read[w] = int.parse(text.trim());
    }
    return PairingWaits(
      handshakeSeconds: read[PairingWait.handshake]!,
      reachSeconds: read[PairingWait.reach]!,
      claimSeconds: read[PairingWait.claim]!,
    );
  }

  Map<String, Object?> toJson() => {'handshake_s': handshakeSeconds, 'reach_s': reachSeconds, 'claim_s': claimSeconds};

  /// What was kept; a value missing or out of range reads as its default.
  static PairingWaits fromJson(Object? decoded) {
    if (decoded is! Map) return const PairingWaits();
    final r = JsonReader.of(decoded, context: 'pairing_waits');
    int pick(String key, int fallback) => switch (r.intOrNull(key)) {
      final n? when n >= minSeconds && n <= maxSeconds => n,
      _ => fallback,
    };
    return PairingWaits(
      handshakeSeconds: pick('handshake_s', defaultHandshakeSeconds),
      reachSeconds: pick('reach_s', defaultReachSeconds),
      claimSeconds: pick('claim_s', defaultClaimSeconds),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is PairingWaits &&
      other.handshakeSeconds == handshakeSeconds &&
      other.reachSeconds == reachSeconds &&
      other.claimSeconds == claimSeconds;

  @override
  int get hashCode => Object.hash(handshakeSeconds, reachSeconds, claimSeconds);
}

/// Where the waits are kept (the app's device storage; tests and the Demo keep them in memory).
abstract interface class PairingWaitsStore {
  Future<PairingWaits> read();

  Future<void> write(PairingWaits waits);
}

/// The waits in the device's storage.
class _SharedPairingWaitsStore implements PairingWaitsStore {
  const _SharedPairingWaitsStore();

  static const _store = PrefsStringStore('pairing_waits');

  @override
  Future<PairingWaits> read() async {
    final raw = await _store.read();
    if (raw == null) return const PairingWaits();
    try {
      return PairingWaits.fromJson(jsonDecode(raw));
    } on FormatException catch (e, st) {
      // a stored value that cannot be read is the defaults, never a failure the person must fix
      TraceLogger.instance.warn('devices', 'the pairing waits kept cannot be read', error: e, stackTrace: st);
      return const PairingWaits();
    } on JsonShapeException catch (e, st) {
      TraceLogger.instance.warn('devices', 'the pairing waits kept are of another shape', error: e, stackTrace: st);
      return const PairingWaits();
    }
  }

  @override
  Future<void> write(PairingWaits waits) => _store.write(jsonEncode(waits.toJson()));
}

/// The waits kept in memory: the Demo's and the tests'.
class InMemoryPairingWaitsStore implements PairingWaitsStore {
  InMemoryPairingWaitsStore([this._waits = const PairingWaits()]);

  PairingWaits _waits;

  @override
  Future<PairingWaits> read() async => _waits;

  @override
  Future<void> write(PairingWaits waits) async => _waits = waits;
}

/// The store; the app uses the device's, the Demo and the tests replace it.
final pairingWaitsStoreProvider = Provider<PairingWaitsStore>((ref) => const _SharedPairingWaitsStore());

/// This device's waits, read once and changed through its controller.
final pairingWaitsProvider = AsyncNotifierProvider<_PairingWaitsController, PairingWaits>(
  _PairingWaitsController.new,
  retry: (_, _) => null,
  name: 'pairingWaitsProvider',
);

class _PairingWaitsController extends AsyncNotifier<PairingWaits> {
  @override
  Future<PairingWaits> build() => ref.watch(pairingWaitsStoreProvider).read();

  /// Keeps [waits] on the device and uses them from now on.
  Future<void> save(PairingWaits waits) async {
    await ref.read(pairingWaitsStoreProvider).write(waits);
    state = AsyncData(waits);
  }
}
