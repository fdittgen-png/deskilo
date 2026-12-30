// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

part 'clock.g.dart';

/// The one seam through which the app reads "now".
///
/// Widget code that calls `DateTime.now()` directly is untestable in the
/// only way that matters: it agrees with the calendar on the machine that
/// runs it. Two tests here asserted the literal month name and a
/// period-bound seeded record; they passed for three weeks and both went
/// red at the 2026-08-01 boundary with no commit in between. A time bomb
/// is not a regression, and bumping the string only resets the fuse.
///
/// Read the clock through [clockProvider] in anything a test will pump.
/// [WorkspaceTime] stays the authority on *which* zone an instant is
/// rendered in — this decides *when* it is.
abstract interface class Clock {
  DateTime now();
}

/// The real clock. The app's default; never used in a widget test.
final class SystemClock implements Clock {
  const SystemClock();

  @override
  DateTime now() => DateTime.now();
}

/// A clock stopped at one instant, so a test asserting "August 2026"
/// still means it in September.
final class FixedClock implements Clock {
  const FixedClock(this.instant);

  final DateTime instant;

  @override
  DateTime now() => instant;
}

/// Where the chosen date of a test business stood when the server answered: the business's moment and this device's own at that instant.
final class BusinessMoment {
  const BusinessMoment({required this.stood, required this.heard, this.until, this.zone});

  /// The moment the business stood on.
  final DateTime stood;

  /// The real moment at which this device heard it.
  final DateTime heard;

  /// Null: the date stands still. Else it runs on at normal speed, up to this moment: the new day begins on the server, with its jobs.
  final DateTime? until;

  /// The time zone of the business, by whose calendar its day is read.
  final String? zone;

  @override
  bool operator ==(Object other) =>
      other is BusinessMoment && other.stood == stood && other.heard == heard && other.until == until && other.zone == zone;

  @override
  int get hashCode => Object.hash(stood, heard, until, zone);
}

/// The clock of a business on a chosen date. It never passes midnight by itself: the next day arrives with the answer that its jobs have run.
final class ChosenClock implements Clock {
  const ChosenClock(this.moment, this.real);

  final BusinessMoment moment;

  /// Real time, by which a running date goes on.
  final Clock real;

  @override
  DateTime now() {
    final until = moment.until;
    if (until == null) return moment.stood;
    final gone = real.now().difference(moment.heard);
    final at = gone.isNegative ? moment.stood : moment.stood.add(gone);
    return at.isBefore(until) ? at : until;
  }
}

/// Real time, whatever date a test business has: for the cache, the trace, retries, throttles, sign-in, presence, notices of the
/// device and everything of Me that belongs to the person.
@Riverpod(keepAlive: true)
Clock realClock(Ref ref) => const SystemClock();

/// The chosen date of the active business; null: it has real time, or it is not known yet. The app installs it (lib/app/system_date_wiring.dart),
/// because this folder knows no features.
@Riverpod(keepAlive: true)
BusinessMoment? businessMoment(Ref ref) => null;

/// The time of the active business: the date chosen for it, else real time. Everything about bookings, money, goods and people of a
/// business reads this one.
@Riverpod(keepAlive: true)
Clock clock(Ref ref) {
  final real = ref.watch(realClockProvider), moment = ref.watch(businessMomentProvider);
  return moment == null ? real : ChosenClock(moment, real);
}

/// The time of one business of a person, for a line of Me that belongs to it. The app installs who knows the businesses.
@Riverpod(keepAlive: true)
Clock clockOf(Ref ref, String workspaceId) => ref.watch(realClockProvider);

/// The test businesses of the person that stand on a chosen date, by their id; empty for everybody else. The app installs it.
final datedBusinessesProvider = Provider<Map<String, BusinessMoment>>((ref) => const {}, name: 'datedBusinessesProvider');

/// Whether the selected business ever had a chosen date, also after it went back to real time; false while it is not known. The app
/// installs it.
final businessHadDateProvider = Provider<bool>((ref) => false, name: 'businessHadDateProvider');

/// Whether the time of the selected business is known, or cannot be read; false while a test business still loads its date. The app
/// installs it.
final businessTimeKnownProvider = Provider<bool>((ref) => true, name: 'businessTimeKnownProvider');

/// The present moment of any business of the person, for a list whose lines belong to several: the date chosen for it, else real time.
final nowOfProvider = Provider<DateTime Function(String businessId)>((ref) {
  final real = ref.watch(realClockProvider), dated = ref.watch(datedBusinessesProvider);
  return (id) => switch (dated[id]) { null => real.now(), final moment => ChosenClock(moment, real).now() };
}, name: 'nowOfProvider');
