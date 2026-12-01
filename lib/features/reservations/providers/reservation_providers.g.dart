// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'reservation_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(reservationRepository)
final reservationRepositoryProvider = ReservationRepositoryProvider._();

final class ReservationRepositoryProvider
    extends
        $FunctionalProvider<
          ReservationRepository,
          ReservationRepository,
          ReservationRepository
        >
    with $Provider<ReservationRepository> {
  ReservationRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reservationRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reservationRepositoryHash();

  @$internal
  @override
  $ProviderElement<ReservationRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ReservationRepository create(Ref ref) {
    return reservationRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ReservationRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ReservationRepository>(value),
    );
  }
}

String _$reservationRepositoryHash() =>
    r'b4935c03584a724a413560dee0ea0f9880e3a6d1';

/// #1855 — where a booking intent is valid: this account on this server.
/// Read at use, never captured: a later login or server switch reads its
/// own ledger. Tests and Demo override it with a fixed scope.

@ProviderFor(bookingIntentScope)
final bookingIntentScopeProvider = BookingIntentScopeProvider._();

/// #1855 — where a booking intent is valid: this account on this server.
/// Read at use, never captured: a later login or server switch reads its
/// own ledger. Tests and Demo override it with a fixed scope.

final class BookingIntentScopeProvider
    extends
        $FunctionalProvider<
          BookingIntentScope,
          BookingIntentScope,
          BookingIntentScope
        >
    with $Provider<BookingIntentScope> {
  /// #1855 — where a booking intent is valid: this account on this server.
  /// Read at use, never captured: a later login or server switch reads its
  /// own ledger. Tests and Demo override it with a fixed scope.
  BookingIntentScopeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookingIntentScopeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookingIntentScopeHash();

  @$internal
  @override
  $ProviderElement<BookingIntentScope> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  BookingIntentScope create(Ref ref) {
    return bookingIntentScope(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BookingIntentScope value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BookingIntentScope>(value),
    );
  }
}

String _$bookingIntentScopeHash() =>
    r'8f8802b057c5fea216d186377b8313afc9de2b2a';

/// #1855 — the interrupted-booking command: durable intent, own-result
/// lookup, resume with the original request.

@ProviderFor(bookingRecovery)
final bookingRecoveryProvider = BookingRecoveryProvider._();

/// #1855 — the interrupted-booking command: durable intent, own-result
/// lookup, resume with the original request.

final class BookingRecoveryProvider
    extends
        $FunctionalProvider<BookingRecovery, BookingRecovery, BookingRecovery>
    with $Provider<BookingRecovery> {
  /// #1855 — the interrupted-booking command: durable intent, own-result
  /// lookup, resume with the original request.
  BookingRecoveryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookingRecoveryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookingRecoveryHash();

  @$internal
  @override
  $ProviderElement<BookingRecovery> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BookingRecovery create(Ref ref) {
    return bookingRecovery(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BookingRecovery value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BookingRecovery>(value),
    );
  }
}

String _$bookingRecoveryHash() => r'27ffee612c113864e24c245e72e152ff63113a4e';

/// #1855 — the bookings this device confirmed in the active workspace
/// whose answer it never read, oldest first. Empty is the normal state.

@ProviderFor(unresolvedBookingIntents)
final unresolvedBookingIntentsProvider = UnresolvedBookingIntentsProvider._();

/// #1855 — the bookings this device confirmed in the active workspace
/// whose answer it never read, oldest first. Empty is the normal state.

final class UnresolvedBookingIntentsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<BookingIntent>>,
          List<BookingIntent>,
          FutureOr<List<BookingIntent>>
        >
    with
        $FutureModifier<List<BookingIntent>>,
        $FutureProvider<List<BookingIntent>> {
  /// #1855 — the bookings this device confirmed in the active workspace
  /// whose answer it never read, oldest first. Empty is the normal state.
  UnresolvedBookingIntentsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'unresolvedBookingIntentsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$unresolvedBookingIntentsHash();

  @$internal
  @override
  $FutureProviderElement<List<BookingIntent>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<BookingIntent>> create(Ref ref) {
    return unresolvedBookingIntents(ref);
  }
}

String _$unresolvedBookingIntentsHash() =>
    r'abd0df3f661a79d4a93d004537bb4ec4d553234a';

/// Reservations of the active workspace intersecting the given LOCAL day
/// (keyed 'yyyy-MM-dd'). Local, not UTC: the user thinks in wall-clock
/// days, and a UTC window shifts the visible day east/west of UTC (#119).

@ProviderFor(reservationsForDay)
final reservationsForDayProvider = ReservationsForDayFamily._();

/// Reservations of the active workspace intersecting the given LOCAL day
/// (keyed 'yyyy-MM-dd'). Local, not UTC: the user thinks in wall-clock
/// days, and a UTC window shifts the visible day east/west of UTC (#119).

final class ReservationsForDayProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Reservation>>,
          List<Reservation>,
          FutureOr<List<Reservation>>
        >
    with
        $FutureModifier<List<Reservation>>,
        $FutureProvider<List<Reservation>> {
  /// Reservations of the active workspace intersecting the given LOCAL day
  /// (keyed 'yyyy-MM-dd'). Local, not UTC: the user thinks in wall-clock
  /// days, and a UTC window shifts the visible day east/west of UTC (#119).
  ReservationsForDayProvider._({
    required ReservationsForDayFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'reservationsForDayProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$reservationsForDayHash();

  @override
  String toString() {
    return r'reservationsForDayProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<Reservation>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Reservation>> create(Ref ref) {
    final argument = this.argument as String;
    return reservationsForDay(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReservationsForDayProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$reservationsForDayHash() =>
    r'850eb9529ee610305d9ecab4f21457ccf7ee03a3';

/// Reservations of the active workspace intersecting the given LOCAL day
/// (keyed 'yyyy-MM-dd'). Local, not UTC: the user thinks in wall-clock
/// days, and a UTC window shifts the visible day east/west of UTC (#119).

final class ReservationsForDayFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<Reservation>>, String> {
  ReservationsForDayFamily._()
    : super(
        retry: null,
        name: r'reservationsForDayProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Reservations of the active workspace intersecting the given LOCAL day
  /// (keyed 'yyyy-MM-dd'). Local, not UTC: the user thinks in wall-clock
  /// days, and a UTC window shifts the visible day east/west of UTC (#119).

  ReservationsForDayProvider call(String dayKey) =>
      ReservationsForDayProvider._(argument: dayKey, from: this);

  @override
  String toString() => r'reservationsForDayProvider';
}

/// My reserved (not yet checked-in) bookings starting within the reminder
/// lookahead (`booking.check_in_reminder_lookahead_days`; its default while the
/// settings cannot be read) — feeds the local check-in reminders (spec §4.3).

@ProviderFor(myUpcomingReservations)
final myUpcomingReservationsProvider = MyUpcomingReservationsProvider._();

/// My reserved (not yet checked-in) bookings starting within the reminder
/// lookahead (`booking.check_in_reminder_lookahead_days`; its default while the
/// settings cannot be read) — feeds the local check-in reminders (spec §4.3).

final class MyUpcomingReservationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Reservation>>,
          List<Reservation>,
          FutureOr<List<Reservation>>
        >
    with
        $FutureModifier<List<Reservation>>,
        $FutureProvider<List<Reservation>> {
  /// My reserved (not yet checked-in) bookings starting within the reminder
  /// lookahead (`booking.check_in_reminder_lookahead_days`; its default while the
  /// settings cannot be read) — feeds the local check-in reminders (spec §4.3).
  MyUpcomingReservationsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myUpcomingReservationsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myUpcomingReservationsHash();

  @$internal
  @override
  $FutureProviderElement<List<Reservation>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Reservation>> create(Ref ref) {
    return myUpcomingReservations(ref);
  }
}

String _$myUpcomingReservationsHash() =>
    r'8c3ea6ddb4263a1b9d98f9767baf6e2434d2b7b9';

/// Reservations of the active workspace intersecting the given LOCAL
/// month (keyed 'yyyy-MM'). See [reservationsForDay] for why local (#119):
/// a UTC key turned the July calendar into a June query east of UTC.

@ProviderFor(reservationsForMonth)
final reservationsForMonthProvider = ReservationsForMonthFamily._();

/// Reservations of the active workspace intersecting the given LOCAL
/// month (keyed 'yyyy-MM'). See [reservationsForDay] for why local (#119):
/// a UTC key turned the July calendar into a June query east of UTC.

final class ReservationsForMonthProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Reservation>>,
          List<Reservation>,
          FutureOr<List<Reservation>>
        >
    with
        $FutureModifier<List<Reservation>>,
        $FutureProvider<List<Reservation>> {
  /// Reservations of the active workspace intersecting the given LOCAL
  /// month (keyed 'yyyy-MM'). See [reservationsForDay] for why local (#119):
  /// a UTC key turned the July calendar into a June query east of UTC.
  ReservationsForMonthProvider._({
    required ReservationsForMonthFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'reservationsForMonthProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$reservationsForMonthHash();

  @override
  String toString() {
    return r'reservationsForMonthProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<Reservation>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Reservation>> create(Ref ref) {
    final argument = this.argument as String;
    return reservationsForMonth(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReservationsForMonthProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$reservationsForMonthHash() =>
    r'51d3cec8754555a970b0c73f488bc49fd833197f';

/// Reservations of the active workspace intersecting the given LOCAL
/// month (keyed 'yyyy-MM'). See [reservationsForDay] for why local (#119):
/// a UTC key turned the July calendar into a June query east of UTC.

final class ReservationsForMonthFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<Reservation>>, String> {
  ReservationsForMonthFamily._()
    : super(
        retry: null,
        name: r'reservationsForMonthProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Reservations of the active workspace intersecting the given LOCAL
  /// month (keyed 'yyyy-MM'). See [reservationsForDay] for why local (#119):
  /// a UTC key turned the July calendar into a June query east of UTC.

  ReservationsForMonthProvider call(String monthKey) =>
      ReservationsForMonthProvider._(argument: monthKey, from: this);

  @override
  String toString() => r'reservationsForMonthProvider';
}

/// #1643 — the calendar-file command, wired to the seams it needs so the
/// button that asks for a file resolves no repository of its own.
///
/// The installation is the backend HOST: a reservation id is unique to a
/// backend, so the two together identify the booking wherever the file
/// is imported — and only a digest of them ever leaves the device.
///
/// Kept alive: the command holds closures that read providers through
/// this `ref` when the member taps Save, long after the preview future
/// completed — an auto-disposed provider would have thrown by then.

@ProviderFor(calendarFiles)
final calendarFilesProvider = CalendarFilesProvider._();

/// #1643 — the calendar-file command, wired to the seams it needs so the
/// button that asks for a file resolves no repository of its own.
///
/// The installation is the backend HOST: a reservation id is unique to a
/// backend, so the two together identify the booking wherever the file
/// is imported — and only a digest of them ever leaves the device.
///
/// Kept alive: the command holds closures that read providers through
/// this `ref` when the member taps Save, long after the preview future
/// completed — an auto-disposed provider would have thrown by then.

final class CalendarFilesProvider
    extends
        $FunctionalProvider<
          AsyncValue<CalendarFiles>,
          CalendarFiles,
          FutureOr<CalendarFiles>
        >
    with $FutureModifier<CalendarFiles>, $FutureProvider<CalendarFiles> {
  /// #1643 — the calendar-file command, wired to the seams it needs so the
  /// button that asks for a file resolves no repository of its own.
  ///
  /// The installation is the backend HOST: a reservation id is unique to a
  /// backend, so the two together identify the booking wherever the file
  /// is imported — and only a digest of them ever leaves the device.
  ///
  /// Kept alive: the command holds closures that read providers through
  /// this `ref` when the member taps Save, long after the preview future
  /// completed — an auto-disposed provider would have thrown by then.
  CalendarFilesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'calendarFilesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$calendarFilesHash();

  @$internal
  @override
  $FutureProviderElement<CalendarFiles> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CalendarFiles> create(Ref ref) {
    return calendarFiles(ref);
  }
}

String _$calendarFilesHash() => r'083bd828b2c0ed92cef2fb39213fa7c6e04218be';

/// #2578 — the place names a list of bookings shows (seat, office, level by
/// id), read from the plan once for the active workspace.

@ProviderFor(bookingTargetNames)
final bookingTargetNamesProvider = BookingTargetNamesProvider._();

/// #2578 — the place names a list of bookings shows (seat, office, level by
/// id), read from the plan once for the active workspace.

final class BookingTargetNamesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// #2578 — the place names a list of bookings shows (seat, office, level by
  /// id), read from the plan once for the active workspace.
  BookingTargetNamesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookingTargetNamesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookingTargetNamesHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return bookingTargetNames(ref);
  }
}

String _$bookingTargetNamesHash() =>
    r'e78fa00a1f52b64ae63c953466a06697326b746c';

/// The level each bookable place stands on (seat, desk, office by id), read
/// from the plan once for the active workspace.

@ProviderFor(bookingTargetLevels)
final bookingTargetLevelsProvider = BookingTargetLevelsProvider._();

/// The level each bookable place stands on (seat, desk, office by id), read
/// from the plan once for the active workspace.

final class BookingTargetLevelsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// The level each bookable place stands on (seat, desk, office by id), read
  /// from the plan once for the active workspace.
  BookingTargetLevelsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookingTargetLevelsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookingTargetLevelsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return bookingTargetLevels(ref);
  }
}

String _$bookingTargetLevelsHash() =>
    r'fd6868a997dcbb886b78dc783569157d71ac4b74';

/// The name of level [levelId], or null when the plan has no such level.

@ProviderFor(bookingLevelName)
final bookingLevelNameProvider = BookingLevelNameFamily._();

/// The name of level [levelId], or null when the plan has no such level.

final class BookingLevelNameProvider
    extends $FunctionalProvider<AsyncValue<String?>, String?, FutureOr<String?>>
    with $FutureModifier<String?>, $FutureProvider<String?> {
  /// The name of level [levelId], or null when the plan has no such level.
  BookingLevelNameProvider._({
    required BookingLevelNameFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'bookingLevelNameProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$bookingLevelNameHash();

  @override
  String toString() {
    return r'bookingLevelNameProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<String?> create(Ref ref) {
    final argument = this.argument as String;
    return bookingLevelName(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is BookingLevelNameProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$bookingLevelNameHash() => r'79c18016eeb1fd1555bbc8a2a592bab8e4c0cfca';

/// The name of level [levelId], or null when the plan has no such level.

final class BookingLevelNameFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<String?>, String> {
  BookingLevelNameFamily._()
    : super(
        retry: null,
        name: r'bookingLevelNameProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The name of level [levelId], or null when the plan has no such level.

  BookingLevelNameProvider call(String levelId) =>
      BookingLevelNameProvider._(argument: levelId, from: this);

  @override
  String toString() => r'bookingLevelNameProvider';
}

/// The bookings of the months, earliest first; empty for a malformed
/// period or a [toMonth] before [fromMonth].

@ProviderFor(periodReservations)
final periodReservationsProvider = PeriodReservationsFamily._();

/// The bookings of the months, earliest first; empty for a malformed
/// period or a [toMonth] before [fromMonth].

final class PeriodReservationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Reservation>>,
          List<Reservation>,
          FutureOr<List<Reservation>>
        >
    with
        $FutureModifier<List<Reservation>>,
        $FutureProvider<List<Reservation>> {
  /// The bookings of the months, earliest first; empty for a malformed
  /// period or a [toMonth] before [fromMonth].
  PeriodReservationsProvider._({
    required PeriodReservationsFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'periodReservationsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$periodReservationsHash();

  @override
  String toString() {
    return r'periodReservationsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<Reservation>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Reservation>> create(Ref ref) {
    final argument = this.argument as (String, String);
    return periodReservations(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PeriodReservationsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$periodReservationsHash() =>
    r'498dec164da59f3ab08942cf6b62c69012aac853';

/// The bookings of the months, earliest first; empty for a malformed
/// period or a [toMonth] before [fromMonth].

final class PeriodReservationsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<Reservation>>,
          (String, String)
        > {
  PeriodReservationsFamily._()
    : super(
        retry: null,
        name: r'periodReservationsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The bookings of the months, earliest first; empty for a malformed
  /// period or a [toMonth] before [fromMonth].

  PeriodReservationsProvider call(String fromMonth, String toMonth) =>
      PeriodReservationsProvider._(argument: (fromMonth, toMonth), from: this);

  @override
  String toString() => r'periodReservationsProvider';
}

/// The bookings of the months on level [levelId] only: a whole-level
/// booking of it, or one of a place standing on it. A place the plan no
/// longer places on a level is left out, never guessed.

@ProviderFor(levelPeriodReservations)
final levelPeriodReservationsProvider = LevelPeriodReservationsFamily._();

/// The bookings of the months on level [levelId] only: a whole-level
/// booking of it, or one of a place standing on it. A place the plan no
/// longer places on a level is left out, never guessed.

final class LevelPeriodReservationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Reservation>>,
          List<Reservation>,
          FutureOr<List<Reservation>>
        >
    with
        $FutureModifier<List<Reservation>>,
        $FutureProvider<List<Reservation>> {
  /// The bookings of the months on level [levelId] only: a whole-level
  /// booking of it, or one of a place standing on it. A place the plan no
  /// longer places on a level is left out, never guessed.
  LevelPeriodReservationsProvider._({
    required LevelPeriodReservationsFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: null,
         name: r'levelPeriodReservationsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$levelPeriodReservationsHash();

  @override
  String toString() {
    return r'levelPeriodReservationsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<Reservation>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Reservation>> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return levelPeriodReservations(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is LevelPeriodReservationsProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$levelPeriodReservationsHash() =>
    r'b64b55626ea96f56fae844911d2a4e6c75924488';

/// The bookings of the months on level [levelId] only: a whole-level
/// booking of it, or one of a place standing on it. A place the plan no
/// longer places on a level is left out, never guessed.

final class LevelPeriodReservationsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<Reservation>>,
          (String, String, String)
        > {
  LevelPeriodReservationsFamily._()
    : super(
        retry: null,
        name: r'levelPeriodReservationsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The bookings of the months on level [levelId] only: a whole-level
  /// booking of it, or one of a place standing on it. A place the plan no
  /// longer places on a level is left out, never guessed.

  LevelPeriodReservationsProvider call(
    String fromMonth,
    String toMonth,
    String levelId,
  ) => LevelPeriodReservationsProvider._(
    argument: (fromMonth, toMonth, levelId),
    from: this,
  );

  @override
  String toString() => r'levelPeriodReservationsProvider';
}

/// The hosts My reservations reads. By default the selected workspace's
/// host alone; the composition root replaces it with every workspace my
/// personal account names (`myReservationsSourcesFromMe`).

@ProviderFor(myReservationsSources)
final myReservationsSourcesProvider = MyReservationsSourcesProvider._();

/// The hosts My reservations reads. By default the selected workspace's
/// host alone; the composition root replaces it with every workspace my
/// personal account names (`myReservationsSourcesFromMe`).

final class MyReservationsSourcesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<MyReservationsSource>>,
          List<MyReservationsSource>,
          FutureOr<List<MyReservationsSource>>
        >
    with
        $FutureModifier<List<MyReservationsSource>>,
        $FutureProvider<List<MyReservationsSource>> {
  /// The hosts My reservations reads. By default the selected workspace's
  /// host alone; the composition root replaces it with every workspace my
  /// personal account names (`myReservationsSourcesFromMe`).
  MyReservationsSourcesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myReservationsSourcesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myReservationsSourcesHash();

  @$internal
  @override
  $FutureProviderElement<List<MyReservationsSource>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<MyReservationsSource>> create(Ref ref) {
    return myReservationsSources(ref);
  }
}

String _$myReservationsSourcesHash() =>
    r'6aa8996e81cc28fc0b88bdcca58365028ab9610d';
