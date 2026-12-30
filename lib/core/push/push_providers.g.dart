// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'push_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(pushConnector)
final pushConnectorProvider = PushConnectorProvider._();

final class PushConnectorProvider
    extends $FunctionalProvider<PushConnector, PushConnector, PushConnector>
    with $Provider<PushConnector> {
  PushConnectorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushConnectorProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushConnectorHash();

  @$internal
  @override
  $ProviderElement<PushConnector> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PushConnector create(Ref ref) {
    return pushConnector(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushConnector value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushConnector>(value),
    );
  }
}

String _$pushConnectorHash() => r'49654a606b6ef052fe395bcbb64b33074469a68e';

/// The registry of this device's address on the server the app is signed in to.

@ProviderFor(pushEndpointRepository)
final pushEndpointRepositoryProvider = PushEndpointRepositoryProvider._();

/// The registry of this device's address on the server the app is signed in to.

final class PushEndpointRepositoryProvider
    extends
        $FunctionalProvider<
          PushEndpointRepository,
          PushEndpointRepository,
          PushEndpointRepository
        >
    with $Provider<PushEndpointRepository> {
  /// The registry of this device's address on the server the app is signed in to.
  PushEndpointRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushEndpointRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushEndpointRepositoryHash();

  @$internal
  @override
  $ProviderElement<PushEndpointRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PushEndpointRepository create(Ref ref) {
    return pushEndpointRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushEndpointRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushEndpointRepository>(value),
    );
  }
}

String _$pushEndpointRepositoryHash() =>
    r'29fb3159c55b6432e0ca2e1da51e0915ad821bf6';

/// Whether the server the app is signed in to gets this device: the open business there has push on. While a business on
/// another server is open the last answer stands, so opening one changes nothing; before there is any, one business of the
/// person there with push on is enough.

@ProviderFor(HomePushAllowed)
final homePushAllowedProvider = HomePushAllowedProvider._();

/// Whether the server the app is signed in to gets this device: the open business there has push on. While a business on
/// another server is open the last answer stands, so opening one changes nothing; before there is any, one business of the
/// person there with push on is enough.
final class HomePushAllowedProvider
    extends $AsyncNotifierProvider<HomePushAllowed, bool> {
  /// Whether the server the app is signed in to gets this device: the open business there has push on. While a business on
  /// another server is open the last answer stands, so opening one changes nothing; before there is any, one business of the
  /// person there with push on is enough.
  HomePushAllowedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'homePushAllowedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$homePushAllowedHash();

  @$internal
  @override
  HomePushAllowed create() => HomePushAllowed();
}

String _$homePushAllowedHash() => r'8a486f1c572b74ff89367c56af651cb1ea62ee37';

/// Whether the server the app is signed in to gets this device: the open business there has push on. While a business on
/// another server is open the last answer stands, so opening one changes nothing; before there is any, one business of the
/// person there with push on is enough.

abstract class _$HomePushAllowed extends $AsyncNotifier<bool> {
  FutureOr<bool> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<bool>, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<bool>, bool>,
              AsyncValue<bool>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// Whether this device needs the push transport at all: for the own server, or because another one is connected, whose
/// businesses are asked one by one when the device registers there.

@ProviderFor(pushWanted)
final pushWantedProvider = PushWantedProvider._();

/// Whether this device needs the push transport at all: for the own server, or because another one is connected, whose
/// businesses are asked one by one when the device registers there.

final class PushWantedProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// Whether this device needs the push transport at all: for the own server, or because another one is connected, whose
  /// businesses are asked one by one when the device registers there.
  PushWantedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushWantedProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushWantedHash();

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    return pushWanted(ref);
  }
}

String _$pushWantedHash() => r'40d25f516688e7db784792fe61305f6b494c80d4';

/// This device at every server of the person. Each server is asked through its own session and only ever hears of its own
/// members.

@ProviderFor(pushRegistration)
final pushRegistrationProvider = PushRegistrationProvider._();

/// This device at every server of the person. Each server is asked through its own session and only ever hears of its own
/// members.

final class PushRegistrationProvider
    extends
        $FunctionalProvider<
          PushRegistration,
          PushRegistration,
          PushRegistration
        >
    with $Provider<PushRegistration> {
  /// This device at every server of the person. Each server is asked through its own session and only ever hears of its own
  /// members.
  PushRegistrationProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushRegistrationProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushRegistrationHash();

  @$internal
  @override
  $ProviderElement<PushRegistration> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  PushRegistration create(Ref ref) {
    return pushRegistration(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PushRegistration value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PushRegistration>(value),
    );
  }
}

String _$pushRegistrationHash() => r'62a0a698810c2c0b5563f3ca585f12a19cc1fd79';

/// Starts the push pipeline once per app run (#72/#428). Watched from
/// the shell; a missing distributor or platform just means local-only.

@ProviderFor(pushBootstrap)
final pushBootstrapProvider = PushBootstrapProvider._();

/// Starts the push pipeline once per app run (#72/#428). Watched from
/// the shell; a missing distributor or platform just means local-only.

final class PushBootstrapProvider
    extends
        $FunctionalProvider<
          AsyncValue<PushService?>,
          PushService?,
          FutureOr<PushService?>
        >
    with $FutureModifier<PushService?>, $FutureProvider<PushService?> {
  /// Starts the push pipeline once per app run (#72/#428). Watched from
  /// the shell; a missing distributor or platform just means local-only.
  PushBootstrapProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'pushBootstrapProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$pushBootstrapHash();

  @$internal
  @override
  $FutureProviderElement<PushService?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PushService?> create(Ref ref) {
    return pushBootstrap(ref);
  }
}

String _$pushBootstrapHash() => r'6b727f654d1c45b19ee92182febc29100334527a';
