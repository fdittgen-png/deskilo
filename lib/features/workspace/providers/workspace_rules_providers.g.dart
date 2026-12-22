// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'workspace_rules_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #2561 L4: open days, hours and closures are the context's calendar; an
/// edit invalidates [workspaceContextProvider].

@ProviderFor(openWeekdays)
final openWeekdaysProvider = OpenWeekdaysProvider._();

/// #2561 L4: open days, hours and closures are the context's calendar; an
/// edit invalidates [workspaceContextProvider].

final class OpenWeekdaysProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<int>>,
          List<int>,
          FutureOr<List<int>>
        >
    with $FutureModifier<List<int>>, $FutureProvider<List<int>> {
  /// #2561 L4: open days, hours and closures are the context's calendar; an
  /// edit invalidates [workspaceContextProvider].
  OpenWeekdaysProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'openWeekdaysProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$openWeekdaysHash();

  @$internal
  @override
  $FutureProviderElement<List<int>> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<List<int>> create(Ref ref) {
    return openWeekdays(ref);
  }
}

String _$openWeekdaysHash() => r'cbad0c88185c0b4fc7c4624f04cb31aace0c6b61';

/// Booking-granularity rule of the active workspace (#200); flexible
/// while no workspace is selected or the key is absent.
// The session-lived default-period controller watches this policy.

@ProviderFor(bookingGranularity)
final bookingGranularityProvider = BookingGranularityProvider._();

/// Booking-granularity rule of the active workspace (#200); flexible
/// while no workspace is selected or the key is absent.
// The session-lived default-period controller watches this policy.

final class BookingGranularityProvider
    extends
        $FunctionalProvider<
          AsyncValue<BookingGranularity>,
          BookingGranularity,
          FutureOr<BookingGranularity>
        >
    with
        $FutureModifier<BookingGranularity>,
        $FutureProvider<BookingGranularity> {
  /// Booking-granularity rule of the active workspace (#200); flexible
  /// while no workspace is selected or the key is absent.
  // The session-lived default-period controller watches this policy.
  BookingGranularityProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookingGranularityProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookingGranularityHash();

  @$internal
  @override
  $FutureProviderElement<BookingGranularity> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BookingGranularity> create(Ref ref) {
    return bookingGranularity(ref);
  }
}

String _$bookingGranularityHash() =>
    r'3716110520803d5fa16aa829e642a43eb05aace2';

/// The #600 booking-policy switches of the active workspace; all OFF
/// while no workspace is selected or the keys are absent.

@ProviderFor(bookingPolicies)
final bookingPoliciesProvider = BookingPoliciesProvider._();

/// The #600 booking-policy switches of the active workspace; all OFF
/// while no workspace is selected or the keys are absent.

final class BookingPoliciesProvider
    extends
        $FunctionalProvider<
          AsyncValue<BookingPolicies>,
          BookingPolicies,
          FutureOr<BookingPolicies>
        >
    with $FutureModifier<BookingPolicies>, $FutureProvider<BookingPolicies> {
  /// The #600 booking-policy switches of the active workspace; all OFF
  /// while no workspace is selected or the keys are absent.
  BookingPoliciesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bookingPoliciesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bookingPoliciesHash();

  @$internal
  @override
  $FutureProviderElement<BookingPolicies> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BookingPolicies> create(Ref ref) {
    return bookingPolicies(ref);
  }
}

String _$bookingPoliciesHash() => r'fbcb72f764ca9790de2ffcdc3be5e3ef1499084f';

/// #1294 — how a newly joining member starts, as the active workspace
/// says. While nothing is configured, what the server applies: the full
/// plan where places are booked, no plan where they are not.

@ProviderFor(newMemberDefaults)
final newMemberDefaultsProvider = NewMemberDefaultsProvider._();

/// #1294 — how a newly joining member starts, as the active workspace
/// says. While nothing is configured, what the server applies: the full
/// plan where places are booked, no plan where they are not.

final class NewMemberDefaultsProvider
    extends
        $FunctionalProvider<
          AsyncValue<NewMemberDefaults>,
          NewMemberDefaults,
          FutureOr<NewMemberDefaults>
        >
    with
        $FutureModifier<NewMemberDefaults>,
        $FutureProvider<NewMemberDefaults> {
  /// #1294 — how a newly joining member starts, as the active workspace
  /// says. While nothing is configured, what the server applies: the full
  /// plan where places are booked, no plan where they are not.
  NewMemberDefaultsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'newMemberDefaultsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$newMemberDefaultsHash();

  @$internal
  @override
  $FutureProviderElement<NewMemberDefaults> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<NewMemberDefaults> create(Ref ref) {
    return newMemberDefaults(ref);
  }
}

String _$newMemberDefaultsHash() => r'32e7d2e1f91db98c03563e1cc9d4e0a19c9bf308';

/// Working day of the active workspace (#446); [WorkHours.defaults]
/// while no workspace is selected or the keys are absent.

@ProviderFor(workHours)
final workHoursProvider = WorkHoursProvider._();

/// Working day of the active workspace (#446); [WorkHours.defaults]
/// while no workspace is selected or the keys are absent.

final class WorkHoursProvider
    extends
        $FunctionalProvider<
          AsyncValue<WorkHours>,
          WorkHours,
          FutureOr<WorkHours>
        >
    with $FutureModifier<WorkHours>, $FutureProvider<WorkHours> {
  /// Working day of the active workspace (#446); [WorkHours.defaults]
  /// while no workspace is selected or the keys are absent.
  WorkHoursProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workHoursProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workHoursHash();

  @$internal
  @override
  $FutureProviderElement<WorkHours> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<WorkHours> create(Ref ref) {
    return workHours(ref);
  }
}

String _$workHoursHash() => r'b4bfefb76991d00c8421aca4665b157a8d888ec4';

/// #1307 S4 — where the active workspace's working day came from. Watches
/// [workHoursProvider], so an edit or a reset re-asks.

@ProviderFor(workHoursProvenance)
final workHoursProvenanceProvider = WorkHoursProvenanceProvider._();

/// #1307 S4 — where the active workspace's working day came from. Watches
/// [workHoursProvider], so an edit or a reset re-asks.

final class WorkHoursProvenanceProvider
    extends
        $FunctionalProvider<
          AsyncValue<WorkHoursProvenance>,
          WorkHoursProvenance,
          FutureOr<WorkHoursProvenance>
        >
    with
        $FutureModifier<WorkHoursProvenance>,
        $FutureProvider<WorkHoursProvenance> {
  /// #1307 S4 — where the active workspace's working day came from. Watches
  /// [workHoursProvider], so an edit or a reset re-asks.
  WorkHoursProvenanceProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workHoursProvenanceProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workHoursProvenanceHash();

  @$internal
  @override
  $FutureProviderElement<WorkHoursProvenance> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<WorkHoursProvenance> create(Ref ref) {
    return workHoursProvenance(ref);
  }
}

String _$workHoursProvenanceHash() =>
    r'01abb85fafea3f0a30700a038ad0464844a0a61c';

/// One-off closure days of the active workspace, ordered by day (#127).

@ProviderFor(closureDays)
final closureDaysProvider = ClosureDaysProvider._();

/// One-off closure days of the active workspace, ordered by day (#127).

final class ClosureDaysProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ClosureDay>>,
          List<ClosureDay>,
          FutureOr<List<ClosureDay>>
        >
    with $FutureModifier<List<ClosureDay>>, $FutureProvider<List<ClosureDay>> {
  /// One-off closure days of the active workspace, ordered by day (#127).
  ClosureDaysProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'closureDaysProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$closureDaysHash();

  @$internal
  @override
  $FutureProviderElement<List<ClosureDay>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ClosureDay>> create(Ref ref) {
    return closureDays(ref);
  }
}

String _$closureDaysHash() => r'4b6fcaaa9636e3d1bbd03d6b7a2e0dabb62b2120';
