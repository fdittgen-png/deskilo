// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timer of the person who is signed in, as the device holds it.
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/device_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../application/time_draft_keeper.dart';
import '../domain/member_time.dart';
import '../domain/time_draft.dart';
import 'member_time_providers.dart';

/// Where the timer of one business is kept: the app wires the encrypted store of the person who is signed in; the Demo and
/// the tests keep it for as long as they are open.
final timeDraftStoreProvider = Provider.family<DeviceStore, String>(
  (ref, workspace) => MemoryDeviceStore(),
  name: 'timeDraftStoreProvider',
);

/// The timer of one business.
final timeDraftsProvider = AsyncNotifierProvider.autoDispose.family<TimeDraftsNotifier, KeptTimeDrafts, String>(
  TimeDraftsNotifier.new,
  name: 'timeDraftsProvider',
  // what the device cannot read does not become readable by itself: the page offers to try again
  retry: (_, _) => null,
);

/// Holds the timer of one [workspace] as the device has it, and changes it there first.
class TimeDraftsNotifier extends AsyncNotifier<KeptTimeDrafts> {
  TimeDraftsNotifier(this.workspace);

  final String workspace;

  late TimeDraftKeeper _keeper;

  /// Reads the timer. A draft whose time the server has goes, whenever the person's time is read: the answer to its Save was
  /// lost, or the app was closed before it came.
  @override
  Future<KeptTimeDrafts> build() {
    _keeper = TimeDraftKeeper(ref.watch(timeDraftStoreProvider(workspace)));
    ref.listen(memberTimeProvider(workspace), (_, book) {
      if (book.value case final book?) unawaited(_dropSaved(book));
    });
    return _read(ref.read(memberTimeProvider(workspace)).value);
  }

  /// Reads the device and takes out what [book] has.
  Future<KeptTimeDrafts> _read(MemberTimeBook? book) async {
    final keeper = _keeper, kept = await keeper.read();
    return book == null ? kept : keeper.update((d) => d.without(_idsOf(book)));
  }

  /// Takes out the drafts [book] has. A device that cannot keep it now is asked again with the next read.
  Future<void> _dropSaved(MemberTimeBook book) async {
    try {
      // the time may be read before the device has answered: what it holds is shown first, then put right
      await future;
      await settle((drafts) => drafts.without(_idsOf(book)));
    } on TimeDraftRefusal catch (e, st) {
      TraceLogger.instance.warn('projects', 'a saved draft stays on the device for now', error: e, stackTrace: st);
    }
  }

  /// The ids of the person's times.
  static Set<String> _idsOf(MemberTimeBook book) => {for (final time in book.times) time.id};

  bool _changing = false;

  /// Makes [act] on what the person sees. False when another window changed it since: what is there now is shown instead. A
  /// second press while the first is written does nothing: it was meant for the same thing.
  Future<bool> change(TimeDrafts Function(TimeDrafts drafts) act) async {
    if (_changing) return true;
    _changing = true;
    try {
      final made = await _keeper.change(await future, act);
      _show(made.kept);
      return made.done;
    } finally {
      _changing = false;
    }
  }

  /// Makes [act] on whatever the device holds, for what is true whoever wrote last.
  Future<void> settle(TimeDrafts Function(TimeDrafts drafts) act) async => _show(await _keeper.update(act));

  /// Begins with an empty timer in place of [unreadable], as the person decided.
  Future<void> beginAgain(TimeDraftsUnreadable unreadable) async => _show(await _keeper.beginAgain(unreadable));

  /// Reads the device again: another window may have changed it, or it did not answer.
  void readAgain() => ref.invalidateSelf();

  /// Shows [kept], unless the page was closed meanwhile.
  void _show(KeptTimeDrafts kept) {
    if (ref.mounted) state = AsyncData(kept);
  }
}
