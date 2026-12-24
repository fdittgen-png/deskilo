// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'client_record_disposal_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The door to the disposal: the app wires the live one on the selected business's client, the Demo its own.

@ProviderFor(clientRecordDisposalRepository)
final clientRecordDisposalRepositoryProvider =
    ClientRecordDisposalRepositoryProvider._();

/// The door to the disposal: the app wires the live one on the selected business's client, the Demo its own.

final class ClientRecordDisposalRepositoryProvider
    extends
        $FunctionalProvider<
          ClientRecordDisposalRepository,
          ClientRecordDisposalRepository,
          ClientRecordDisposalRepository
        >
    with $Provider<ClientRecordDisposalRepository> {
  /// The door to the disposal: the app wires the live one on the selected business's client, the Demo its own.
  ClientRecordDisposalRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clientRecordDisposalRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clientRecordDisposalRepositoryHash();

  @$internal
  @override
  $ProviderElement<ClientRecordDisposalRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ClientRecordDisposalRepository create(Ref ref) {
    return clientRecordDisposalRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClientRecordDisposalRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClientRecordDisposalRepository>(
        value,
      ),
    );
  }
}

String _$clientRecordDisposalRepositoryHash() =>
    r'514c2ef8f0c53204dd698dd4b93b457c55db10e0';

/// What is due and what is to review on [day], or today without one. A failure is shown with its retry.

@ProviderFor(clientRecordDisposalPreview)
final clientRecordDisposalPreviewProvider =
    ClientRecordDisposalPreviewFamily._();

/// What is due and what is to review on [day], or today without one. A failure is shown with its retry.

final class ClientRecordDisposalPreviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<DisposalPreview>,
          DisposalPreview,
          FutureOr<DisposalPreview>
        >
    with $FutureModifier<DisposalPreview>, $FutureProvider<DisposalPreview> {
  /// What is due and what is to review on [day], or today without one. A failure is shown with its retry.
  ClientRecordDisposalPreviewProvider._({
    required ClientRecordDisposalPreviewFamily super.from,
    required (String, DateTime?) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientRecordDisposalPreviewProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordDisposalPreviewHash();

  @override
  String toString() {
    return r'clientRecordDisposalPreviewProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<DisposalPreview> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<DisposalPreview> create(Ref ref) {
    final argument = this.argument as (String, DateTime?);
    return clientRecordDisposalPreview(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ClientRecordDisposalPreviewProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordDisposalPreviewHash() =>
    r'62a6fb729a5c558f8534fa07f24595ad31c074e8';

/// What is due and what is to review on [day], or today without one. A failure is shown with its retry.

final class ClientRecordDisposalPreviewFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<DisposalPreview>,
          (String, DateTime?)
        > {
  ClientRecordDisposalPreviewFamily._()
    : super(
        retry: _noRetry,
        name: r'clientRecordDisposalPreviewProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// What is due and what is to review on [day], or today without one. A failure is shown with its retry.

  ClientRecordDisposalPreviewProvider call(String workspaceId, DateTime? day) =>
      ClientRecordDisposalPreviewProvider._(
        argument: (workspaceId, day),
        from: this,
      );

  @override
  String toString() => r'clientRecordDisposalPreviewProvider';
}

/// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
/// it there; it belongs to the person signed in and goes with them.

@ProviderFor(ClientRecordDisposal)
final clientRecordDisposalProvider = ClientRecordDisposalFamily._();

/// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
/// it there; it belongs to the person signed in and goes with them.
final class ClientRecordDisposalProvider
    extends $NotifierProvider<ClientRecordDisposal, DisposalStage> {
  /// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
  /// it there; it belongs to the person signed in and goes with them.
  ClientRecordDisposalProvider._({
    required ClientRecordDisposalFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'clientRecordDisposalProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordDisposalHash();

  @override
  String toString() {
    return r'clientRecordDisposalProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  ClientRecordDisposal create() => ClientRecordDisposal();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DisposalStage value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DisposalStage>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is ClientRecordDisposalProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordDisposalHash() =>
    r'8b39b8835036441a6a831720177018c69596e86b';

/// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
/// it there; it belongs to the person signed in and goes with them.

final class ClientRecordDisposalFamily extends $Family
    with
        $ClassFamilyOverride<
          ClientRecordDisposal,
          DisposalStage,
          DisposalStage,
          DisposalStage,
          String
        > {
  ClientRecordDisposalFamily._()
    : super(
        retry: null,
        name: r'clientRecordDisposalProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
  /// it there; it belongs to the person signed in and goes with them.

  ClientRecordDisposalProvider call(String workspaceId) =>
      ClientRecordDisposalProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'clientRecordDisposalProvider';
}

/// The disposal of one business. While an answer is out it is kept, so that whoever leaves the page and comes back finds
/// it there; it belongs to the person signed in and goes with them.

abstract class _$ClientRecordDisposal extends $Notifier<DisposalStage> {
  late final _$args = ref.$arg as String;
  String get workspaceId => _$args;

  DisposalStage build(String workspaceId);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<DisposalStage, DisposalStage>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<DisposalStage, DisposalStage>,
              DisposalStage,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
