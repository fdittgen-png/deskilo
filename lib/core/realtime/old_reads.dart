// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5851 -- somebody who looks at a page anew sees what is on the server, not what this device read this morning. The live
// feed carries what changes by the minute; the purchase order, the bank movement or the stock movement of a colleague is
// not worth a message to everybody. Such a list is read again when it is older than the break after which the app reads
// everything again, at the moments a person turns to it: the app comes back, a page opens, what lay over it closes. The
// old rows stay until the new ones are there, and nothing is read under a form somebody is filling in.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase, ProviderOrFamily;

import '../backend/server_reach.dart';
import '../time/clock.dart';
import '../ui/app_durations.dart';
import '../ui/open_modal.dart';
import '../ui/unsaved_changes_guard.dart';
import 'resume_resync.dart';

/// Notes when each of [reads] was last asked, in the scope it observes.
final class ReadAges extends ProviderObserver {
  /// Follows [reads] by the real time of [clock]. Those of [steady] do not grow old while the app stays open.
  ReadAges({required this.clock, required this.reads, this.steady = const {}});

  /// Real time: a list grows old by it, whatever date a test business has.
  final Clock clock;

  /// The reads, or their families, that no feed keeps current.
  final Set<ProviderOrFamily> reads;

  /// Those of [reads] that other reads are worked out from: read again under an open page they would blank it, so they
  /// are read again after a break only.
  final Set<ProviderOrFamily> steady;

  final _asked = <ProviderBase<Object?>, DateTime>{};

  /// The reads that are still held and were asked [age] ago or earlier; [afterBreak] counts the steady ones too.
  Set<ProviderBase<Object?>> olderThan(Duration age, {required bool afterBreak}) {
    final now = clock.now();
    return {
      for (final MapEntry(key: read, value: at) in _asked.entries)
        if (now.difference(at) >= age && (afterBreak || !_in(steady, read))) read,
    };
  }

  /// Notes that [read] is being asked: when it starts, when it answers, and when it is marked to be read again.
  void asked(ProviderBase<Object?> read) => _asked[read] = clock.now();

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) => _heard(context.provider);

  @override
  void didUpdateProvider(ProviderObserverContext context, Object? previousValue, Object? newValue) =>
      _heard(context.provider);

  @override
  void didDisposeProvider(ProviderObserverContext context) => _asked.remove(context.provider);

  void _heard(ProviderBase<Object?> read) => _in(reads, read) ? asked(read) : null;

  static bool _in(Set<ProviderOrFamily> reads, ProviderBase<Object?> read) =>
      reads.contains(read) || reads.contains(read.from);
}

/// The ages the app's own scope keeps; it knows no read until the app says which ones count.
final readAgesProvider = Provider<ReadAges>(
  (ref) => ReadAges(clock: ref.watch(realClockProvider), reads: const {}),
  name: 'readAgesProvider',
);

/// Reads the old ones again when a person looks at a page anew.
final oldReadsProvider = Provider<OldReads>((ref) {
  final old = OldReads._(ref);
  void closed() => modalOpen.value ? null : old.pageShown();
  modalOpen.addListener(closed);
  ref.onDispose(() {
    modalOpen.removeListener(closed);
    old._settling?.cancel();
  });
  return old;
}, name: 'oldReadsProvider');

/// See [oldReadsProvider].
class OldReads {
  OldReads._(this._ref);

  final Ref _ref;
  Timer? _settling;
  bool _afterBreak = false;

  /// The app was away for as long as a list may be old, or heard nothing for a while. Nobody knows yet whether the
  /// connection is back.
  void cameBack() {
    _afterBreak = true;
    if (_old.isNotEmpty) _ref.read(serverReachProvider).unsure();
    pageShown();
  }

  /// A page opened, or what lay over it closed. What it does not show is only marked, and read when its page opens.
  void pageShown() {
    if (_settling != null || _old.isEmpty) return;
    // the page that was left still listens while it slides away
    _settling = Timer(AppDurations.pageSettled, () async {
      await _ref.read(serverReachProvider).reached;
      if (!_ref.mounted) return;
      _settling = null;
      if (modalOpen.value || LeaveGuards.holdUnsaved) return;
      final ages = _ref.read(readAgesProvider);
      for (final read in _old) {
        ages.asked(read);
        _ref.invalidate(read);
      }
      _afterBreak = false;
    });
  }

  Set<ProviderBase<Object?>> get _old =>
      _ref.read(readAgesProvider).olderThan(_ref.read(resumeResyncAfterProvider), afterBreak: _afterBreak);
}
