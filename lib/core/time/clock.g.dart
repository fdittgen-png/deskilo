// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'clock.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Real time, whatever date a test business has: for the cache, the trace, retries, throttles, sign-in, presence, notices of the
/// device and everything of Me that belongs to the person.

@ProviderFor(realClock)
final realClockProvider = RealClockProvider._();

/// Real time, whatever date a test business has: for the cache, the trace, retries, throttles, sign-in, presence, notices of the
/// device and everything of Me that belongs to the person.

final class RealClockProvider extends $FunctionalProvider<Clock, Clock, Clock>
    with $Provider<Clock> {
  /// Real time, whatever date a test business has: for the cache, the trace, retries, throttles, sign-in, presence, notices of the
  /// device and everything of Me that belongs to the person.
  RealClockProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'realClockProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$realClockHash();

  @$internal
  @override
  $ProviderElement<Clock> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Clock create(Ref ref) {
    return realClock(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Clock value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Clock>(value),
    );
  }
}

String _$realClockHash() => r'04607804ecb481e7532e60046637158ec53311d3';

/// The chosen date of the active business; null: it has real time, or it is not known yet. The app installs it (lib/app/system_date_wiring.dart),
/// because this folder knows no features.

@ProviderFor(businessMoment)
final businessMomentProvider = BusinessMomentProvider._();

/// The chosen date of the active business; null: it has real time, or it is not known yet. The app installs it (lib/app/system_date_wiring.dart),
/// because this folder knows no features.

final class BusinessMomentProvider
    extends
        $FunctionalProvider<BusinessMoment?, BusinessMoment?, BusinessMoment?>
    with $Provider<BusinessMoment?> {
  /// The chosen date of the active business; null: it has real time, or it is not known yet. The app installs it (lib/app/system_date_wiring.dart),
  /// because this folder knows no features.
  BusinessMomentProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'businessMomentProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$businessMomentHash();

  @$internal
  @override
  $ProviderElement<BusinessMoment?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  BusinessMoment? create(Ref ref) {
    return businessMoment(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BusinessMoment? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BusinessMoment?>(value),
    );
  }
}

String _$businessMomentHash() => r'94c5a85138ac2ea1fe0a00a43fea92ecaeccaef7';

/// The time of the active business: the date chosen for it, else real time. Everything about bookings, money, goods and people of a
/// business reads this one.

@ProviderFor(clock)
final clockProvider = ClockProvider._();

/// The time of the active business: the date chosen for it, else real time. Everything about bookings, money, goods and people of a
/// business reads this one.

final class ClockProvider extends $FunctionalProvider<Clock, Clock, Clock>
    with $Provider<Clock> {
  /// The time of the active business: the date chosen for it, else real time. Everything about bookings, money, goods and people of a
  /// business reads this one.
  ClockProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clockProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clockHash();

  @$internal
  @override
  $ProviderElement<Clock> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Clock create(Ref ref) {
    return clock(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Clock value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Clock>(value),
    );
  }
}

String _$clockHash() => r'3d34260d8246bc4015ed46915955151efe6df005';

/// The time of one business of a person, for a line of Me that belongs to it. The app installs who knows the businesses.

@ProviderFor(clockOf)
final clockOfProvider = ClockOfFamily._();

/// The time of one business of a person, for a line of Me that belongs to it. The app installs who knows the businesses.

final class ClockOfProvider extends $FunctionalProvider<Clock, Clock, Clock>
    with $Provider<Clock> {
  /// The time of one business of a person, for a line of Me that belongs to it. The app installs who knows the businesses.
  ClockOfProvider._({
    required ClockOfFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'clockOfProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clockOfHash();

  @override
  String toString() {
    return r'clockOfProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<Clock> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  Clock create(Ref ref) {
    final argument = this.argument as String;
    return clockOf(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Clock value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Clock>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ClockOfProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clockOfHash() => r'9728cc5c8016bbd13631482686c8bc5262536980';

/// The time of one business of a person, for a line of Me that belongs to it. The app installs who knows the businesses.

final class ClockOfFamily extends $Family
    with $FunctionalFamilyOverride<Clock, String> {
  ClockOfFamily._()
    : super(
        retry: null,
        name: r'clockOfProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// The time of one business of a person, for a line of Me that belongs to it. The app installs who knows the businesses.

  ClockOfProvider call(String workspaceId) =>
      ClockOfProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'clockOfProvider';
}
