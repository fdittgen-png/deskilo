// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Reads and changes the timer kept on the device. Two windows of the app may be open on one account: a change is written
// only over the state it was made from, and nothing is said to have happened that the device does not hold.
import '../../../core/failure/app_failure.dart' show TypedRefusal;
import '../../../core/storage/device_store.dart';
import '../../../core/trace/trace_logger.dart';
import '../data/time_draft_store.dart';
import '../domain/time_draft.dart';

/// The drafts as the device holds them, with the very text they were read from ([raw], null for nothing).
typedef KeptTimeDrafts = ({String? raw, TimeDrafts drafts});

/// Why the device did not do what was asked of the timer.
sealed class TimeDraftRefusal implements TypedRefusal {
  const TimeDraftRefusal();
}

/// The storage of the device did not answer; it is asked again, nothing is dropped.
class TimeDraftsUnavailable extends TimeDraftRefusal {
  const TimeDraftsUnavailable();
}

/// What the device holds is no timer this app can read: a later version wrote it, or it is damaged. Nothing is written over
/// it until the person decides to begin again.
class TimeDraftsUnreadable extends TimeDraftRefusal {
  const TimeDraftsUnreadable(this.raw);

  /// What the device holds.
  final String raw;
}

/// The device could not keep a change, for want of room for example: what was there before stands.
class TimeDraftsNotKept extends TimeDraftRefusal {
  const TimeDraftsNotKept();
}

/// Keeps the drafts of one person in one business on this device.
class TimeDraftKeeper {
  const TimeDraftKeeper(this._store);

  final DeviceStore _store;

  /// What the device holds. It throws [TimeDraftsUnavailable] or [TimeDraftsUnreadable].
  Future<KeptTimeDrafts> read() async {
    final String? raw;
    try {
      raw = await _store.read();
    } on Object catch (e, st) {
      _warn('the timer could not be read from the device', e, st);
      Error.throwWithStackTrace(const TimeDraftsUnavailable(), st);
    }
    if (raw == null) return (raw: null, drafts: const TimeDrafts());
    try {
      return (raw: raw, drafts: timeDraftsFromText(raw));
    } on Object catch (e, st) {
      _warn('the timer on the device is not readable', e, st);
      Error.throwWithStackTrace(TimeDraftsUnreadable(raw), st);
    }
  }

  /// Makes [act] on what the person [seen]. When another window changed it since, nothing is done ([done] is false) and
  /// what is there now comes back, for the person to look at before they press again.
  Future<({KeptTimeDrafts kept, bool done})> change(
    KeptTimeDrafts seen,
    TimeDrafts Function(TimeDrafts drafts) act,
  ) async {
    final drafts = act(seen.drafts);
    if (identical(drafts, seen.drafts)) return (kept: seen, done: true);
    final raw = timeDraftsToText(drafts);
    return await _write(seen.raw, raw)
        ? (kept: (raw: raw, drafts: drafts), done: true)
        : (kept: await read(), done: false);
  }

  /// Makes [act] on whatever the device holds, for what is true whoever wrote last: the server has a time, or refused it.
  Future<KeptTimeDrafts> update(TimeDrafts Function(TimeDrafts drafts) act) async {
    var made = await change(await read(), act);
    while (!made.done) {
      made = await change(made.kept, act);
    }
    return made.kept;
  }

  /// Begins with an empty timer in place of [unreadable], as the person decided. What another window wrote meanwhile stays.
  Future<KeptTimeDrafts> beginAgain(TimeDraftsUnreadable unreadable) async {
    await _write(unreadable.raw, timeDraftsToText(const TimeDrafts()));
    return read();
  }

  /// Writes [raw] over [expected]; false when something else is there. A write that failed may have landed all the same, so
  /// the device is asked before [TimeDraftsNotKept] is thrown.
  Future<bool> _write(String? expected, String raw) async {
    try {
      return await _store.writeIf(expected, raw);
    } on Object catch (e, st) {
      _warn('the timer could not be kept on the device', e, st);
      if (await _holds(raw)) return true;
      Error.throwWithStackTrace(const TimeDraftsNotKept(), st);
    }
  }

  /// Whether the device holds [raw]; a storage that does not answer does not.
  Future<bool> _holds(String raw) async {
    try {
      return await _store.read() == raw;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('projects', 'the timer could not be read again', error: e, stackTrace: st);
      return false;
    }
  }

  /// Leaves a line on what the storage of the device did; it never holds what was kept.
  static void _warn(String message, Object error, StackTrace stackTrace) => TraceLogger.instance.warn(
    'projects',
    message,
    error: error is FormatException ? error.message : error,
    stackTrace: stackTrace,
  );
}
