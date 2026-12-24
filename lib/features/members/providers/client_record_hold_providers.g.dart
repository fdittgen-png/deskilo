// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'client_record_hold_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The door to the holds: the app wires the live one on the selected business's client, the Demo its own.

@ProviderFor(clientRecordHoldsRepository)
final clientRecordHoldsRepositoryProvider =
    ClientRecordHoldsRepositoryProvider._();

/// The door to the holds: the app wires the live one on the selected business's client, the Demo its own.

final class ClientRecordHoldsRepositoryProvider
    extends
        $FunctionalProvider<
          ClientRecordHoldsRepository,
          ClientRecordHoldsRepository,
          ClientRecordHoldsRepository
        >
    with $Provider<ClientRecordHoldsRepository> {
  /// The door to the holds: the app wires the live one on the selected business's client, the Demo its own.
  ClientRecordHoldsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clientRecordHoldsRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clientRecordHoldsRepositoryHash();

  @$internal
  @override
  $ProviderElement<ClientRecordHoldsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ClientRecordHoldsRepository create(Ref ref) {
    return clientRecordHoldsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClientRecordHoldsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClientRecordHoldsRepository>(value),
    );
  }
}

String _$clientRecordHoldsRepositoryHash() =>
    r'dc20da7c331517978debe70f6b97126547e18584';

/// Placing and releasing holds, and naming the policy of a record.

@ProviderFor(clientRecordHoldCommands)
final clientRecordHoldCommandsProvider = ClientRecordHoldCommandsProvider._();

/// Placing and releasing holds, and naming the policy of a record.

final class ClientRecordHoldCommandsProvider
    extends
        $FunctionalProvider<
          ClientRecordHoldCommands,
          ClientRecordHoldCommands,
          ClientRecordHoldCommands
        >
    with $Provider<ClientRecordHoldCommands> {
  /// Placing and releasing holds, and naming the policy of a record.
  ClientRecordHoldCommandsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clientRecordHoldCommandsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clientRecordHoldCommandsHash();

  @$internal
  @override
  $ProviderElement<ClientRecordHoldCommands> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ClientRecordHoldCommands create(Ref ref) {
    return clientRecordHoldCommands(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClientRecordHoldCommands value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClientRecordHoldCommands>(value),
    );
  }
}

String _$clientRecordHoldCommandsHash() =>
    r'ee51384c21bdce9aa9a3c77caa945f482fc8aa40';

/// The policies a record can be put under now, read when a person is about to name one.

@ProviderFor(clientRecordPolicies)
final clientRecordPoliciesProvider = ClientRecordPoliciesFamily._();

/// The policies a record can be put under now, read when a person is about to name one.

final class ClientRecordPoliciesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<NamablePolicy>>,
          List<NamablePolicy>,
          FutureOr<List<NamablePolicy>>
        >
    with
        $FutureModifier<List<NamablePolicy>>,
        $FutureProvider<List<NamablePolicy>> {
  /// The policies a record can be put under now, read when a person is about to name one.
  ClientRecordPoliciesProvider._({
    required ClientRecordPoliciesFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientRecordPoliciesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordPoliciesHash();

  @override
  String toString() {
    return r'clientRecordPoliciesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<NamablePolicy>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<NamablePolicy>> create(Ref ref) {
    final argument = this.argument as String;
    return clientRecordPolicies(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ClientRecordPoliciesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordPoliciesHash() =>
    r'2c2fa2d76acfe0a3e2678b3a88502b6b310c7931';

/// The policies a record can be put under now, read when a person is about to name one.

final class ClientRecordPoliciesFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<NamablePolicy>>, String> {
  ClientRecordPoliciesFamily._()
    : super(
        retry: _noRetry,
        name: r'clientRecordPoliciesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The policies a record can be put under now, read when a person is about to name one.

  ClientRecordPoliciesProvider call(String workspaceId) =>
      ClientRecordPoliciesProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'clientRecordPoliciesProvider';
}

/// The holds in place in one business, a page at a time.

@ProviderFor(ClientRecordHolds)
final clientRecordHoldsProvider = ClientRecordHoldsFamily._();

/// The holds in place in one business, a page at a time.
final class ClientRecordHoldsProvider
    extends $AsyncNotifierProvider<ClientRecordHolds, ClientRecordHoldsShown> {
  /// The holds in place in one business, a page at a time.
  ClientRecordHoldsProvider._({
    required ClientRecordHoldsFamily super.from,
    required String super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientRecordHoldsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordHoldsHash();

  @override
  String toString() {
    return r'clientRecordHoldsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  ClientRecordHolds create() => ClientRecordHolds();

  @override
  bool operator ==(Object other) {
    return other is ClientRecordHoldsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordHoldsHash() => r'cd8f343e3eb04c44c67c63d455dd4bc88bb2f70c';

/// The holds in place in one business, a page at a time.

final class ClientRecordHoldsFamily extends $Family
    with
        $ClassFamilyOverride<
          ClientRecordHolds,
          AsyncValue<ClientRecordHoldsShown>,
          ClientRecordHoldsShown,
          FutureOr<ClientRecordHoldsShown>,
          String
        > {
  ClientRecordHoldsFamily._()
    : super(
        retry: _noRetry,
        name: r'clientRecordHoldsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The holds in place in one business, a page at a time.

  ClientRecordHoldsProvider call(String workspaceId) =>
      ClientRecordHoldsProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'clientRecordHoldsProvider';
}

/// The holds in place in one business, a page at a time.

abstract class _$ClientRecordHolds
    extends $AsyncNotifier<ClientRecordHoldsShown> {
  late final _$args = ref.$arg as String;
  String get workspaceId => _$args;

  FutureOr<ClientRecordHoldsShown> build(String workspaceId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<ClientRecordHoldsShown>, ClientRecordHoldsShown>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<ClientRecordHoldsShown>,
                ClientRecordHoldsShown
              >,
              AsyncValue<ClientRecordHoldsShown>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
