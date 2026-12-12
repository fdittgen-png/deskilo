// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S2b -- "Remind me tomorrow" on a Needs-you row of Me › Today. The row leaves Today until the next local day;
// nothing changes on the server, and the item itself still waits where it lives (Finances, Applications, Messages).
// The choice is kept on this device only. A store that cannot be read hides nothing: Today shows every item.
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_stores.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';

/// The device's copy: item key → the first local day (yyyy-mm-dd) it shows again.
abstract class MeSnoozeStore {
  Future<Map<String, String>> read();
  Future<void> write(Map<String, String> until);
}

class _PrefsMeSnoozeStore implements MeSnoozeStore {
  const _PrefsMeSnoozeStore();

  static const _prefs = PrefsStringStore('me_snoozed');

  @override
  Future<Map<String, String>> read() async {
    final raw = await _prefs.read();
    if (raw == null) return const {};
    final decoded = jsonDecode(raw);
    return decoded is Map ? {for (final e in decoded.entries) '${e.key}': '${e.value}'} : const {};
  }

  @override
  Future<void> write(Map<String, String> until) => _prefs.write(until.isEmpty ? null : jsonEncode(until));
}

final meSnoozeStoreProvider = Provider<MeSnoozeStore>((ref) => const _PrefsMeSnoozeStore());

/// The day key of [at] in local time.
String meSnoozeDay(DateTime at) =>
    '${at.year.toString().padLeft(4, '0')}-${at.month.toString().padLeft(2, '0')}-${at.day.toString().padLeft(2, '0')}';

/// The item keys hidden from Today right now.
final meSnoozeProvider = AsyncNotifierProvider<MeSnoozeNotifier, Map<String, String>>(MeSnoozeNotifier.new);

class MeSnoozeNotifier extends AsyncNotifier<Map<String, String>> {
  @override
  Future<Map<String, String>> build() async {
    try {
      final today = meSnoozeDay(ref.watch(clockProvider).now());
      // A day that has come is forgotten: the store never grows with old choices.
      return {
        for (final e in (await ref.watch(meSnoozeStoreProvider).read()).entries)
          if (e.value.compareTo(today) > 0) e.key: e.value,
      };
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'me', 'me_snooze: unreadable store shows everything', error: e, stackTrace: st);
      return const {};
    }
  }

  /// Whether [key] is hidden today.
  bool hides(String key) => state.value?.containsKey(key) ?? false;

  /// Hides [key] until the next local day.
  Future<void> snooze(String key) async {
    final now = ref.read(clockProvider).now();
    await _set({...?state.value, key: meSnoozeDay(DateTime(now.year, now.month, now.day + 1))});
  }

  /// Shows [key] again (Undo).
  Future<void> wake(String key) async => _set({...?state.value}..remove(key));

  Future<void> _set(Map<String, String> next) async {
    state = AsyncData(next);
    try {
      await ref.read(meSnoozeStoreProvider).write(next);
    } on Object catch (e, st) {
      // Kept for this session even when the device refuses to store it.
      TraceLogger.instance.log(TraceLevel.debug, 'me', 'me_snooze: write failed', error: e, stackTrace: st);
    }
  }
}
