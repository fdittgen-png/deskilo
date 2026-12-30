// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 S2b -- "Remind me tomorrow" on a Needs-you row of Me › Today. The row leaves Today for a day; nothing changes
// on the server, and the item itself still waits where it lives (Finances, Applications, Messages). The choice is kept
// on this device only, as the instant the row shows again. A store that cannot be read hides nothing.
import 'dart:convert';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/prefs_stores.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';

/// How long a snoozed row stays away: until the same time tomorrow.
const Duration _snoozeFor = Duration(days: 1);

/// The business of an item by whose day it comes back: that of a document; empty for what belongs to the person.
String _businessOf(String key) => switch (key.split('|')) { ['document', final business, ...] => business, _ => '' };

/// Whether an item hidden [until] then is away at [now]. Never for longer than it was asked for: a test business can go back to an
/// earlier date.
bool _hides(DateTime until, DateTime now) => until.isAfter(now) && !until.isAfter(now.add(_snoozeFor));

/// The device's copy: item key → the instant (UTC, ISO 8601) it shows again.
@visibleForTesting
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

@visibleForTesting
final meSnoozeStoreProvider = Provider<MeSnoozeStore>((ref) => const _PrefsMeSnoozeStore());

/// The item keys hidden from Today right now, each with the instant it shows again.
final meSnoozeProvider = AsyncNotifierProvider<_MeSnoozeNotifier, Map<String, String>>(_MeSnoozeNotifier.new, name: 'meSnoozeProvider');

class _MeSnoozeNotifier extends AsyncNotifier<Map<String, String>> {
  @override
  Future<Map<String, String>> build() async {
    try {
      final nowOf = ref.watch(nowOfProvider);
      // A row whose day has passed is forgotten: the store never grows with old choices.
      return {
        for (final e in (await ref.watch(meSnoozeStoreProvider).read()).entries)
          if (DateTime.tryParse(e.value) case final until? when _hides(until, nowOf(_businessOf(e.key)))) e.key: e.value,
      };
    } on Object catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'me', 'me_snooze: unreadable store shows everything', error: e, stackTrace: st);
      return const {};
    }
  }

  /// Hides [key] until the same time tomorrow.
  Future<void> snooze(String key) async =>
      _set({...?state.value, key: ref.read(nowOfProvider)(_businessOf(key)).add(_snoozeFor).toUtc().toIso8601String()});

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
