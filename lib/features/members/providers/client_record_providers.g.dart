// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'client_record_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The door to the selected business's client records: the app wires the live one (`clientRecordsFromApp`), on the
/// selected business's client; the tests replace it.

@ProviderFor(clientRecordRepository)
final clientRecordRepositoryProvider = ClientRecordRepositoryProvider._();

/// The door to the selected business's client records: the app wires the live one (`clientRecordsFromApp`), on the
/// selected business's client; the tests replace it.

final class ClientRecordRepositoryProvider
    extends
        $FunctionalProvider<
          ClientRecordRepository,
          ClientRecordRepository,
          ClientRecordRepository
        >
    with $Provider<ClientRecordRepository> {
  /// The door to the selected business's client records: the app wires the live one (`clientRecordsFromApp`), on the
  /// selected business's client; the tests replace it.
  ClientRecordRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clientRecordRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clientRecordRepositoryHash();

  @$internal
  @override
  $ProviderElement<ClientRecordRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ClientRecordRepository create(Ref ref) {
    return clientRecordRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClientRecordRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClientRecordRepository>(value),
    );
  }
}

String _$clientRecordRepositoryHash() =>
    r'8d217b98c18e6cedd853b4f9c4f4e5c68af9f6f6';

/// Writing notes and recording consents, behind the form's own checks.

@ProviderFor(clientRecordCommands)
final clientRecordCommandsProvider = ClientRecordCommandsProvider._();

/// Writing notes and recording consents, behind the form's own checks.

final class ClientRecordCommandsProvider
    extends
        $FunctionalProvider<
          ClientRecordCommands,
          ClientRecordCommands,
          ClientRecordCommands
        >
    with $Provider<ClientRecordCommands> {
  /// Writing notes and recording consents, behind the form's own checks.
  ClientRecordCommandsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clientRecordCommandsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clientRecordCommandsHash();

  @$internal
  @override
  $ProviderElement<ClientRecordCommands> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ClientRecordCommands create(Ref ref) {
    return clientRecordCommands(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ClientRecordCommands value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ClientRecordCommands>(value),
    );
  }
}

String _$clientRecordCommandsHash() =>
    r'711ee3c126917fc6dca8686922fa32015e7ac1a8';

/// The records of one customer (key: the business, the customer) the reader may open.

@ProviderFor(clientRecordsOf)
final clientRecordsOfProvider = ClientRecordsOfFamily._();

/// The records of one customer (key: the business, the customer) the reader may open.

final class ClientRecordsOfProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ClientRecordSummary>>,
          List<ClientRecordSummary>,
          FutureOr<List<ClientRecordSummary>>
        >
    with
        $FutureModifier<List<ClientRecordSummary>>,
        $FutureProvider<List<ClientRecordSummary>> {
  /// The records of one customer (key: the business, the customer) the reader may open.
  ClientRecordsOfProvider._({
    required ClientRecordsOfFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientRecordsOfProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordsOfHash();

  @override
  String toString() {
    return r'clientRecordsOfProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<ClientRecordSummary>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ClientRecordSummary>> create(Ref ref) {
    final argument = this.argument as (String, String);
    return clientRecordsOf(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ClientRecordsOfProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordsOfHash() => r'853d825038c5c3f8608c7643e0273a9b8f9fccca';

/// The records of one customer (key: the business, the customer) the reader may open.

final class ClientRecordsOfFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<ClientRecordSummary>>,
          (String, String)
        > {
  ClientRecordsOfFamily._()
    : super(
        retry: _noRetry,
        name: r'clientRecordsOfProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The records of one customer (key: the business, the customer) the reader may open.

  ClientRecordsOfProvider call(String workspaceId, String memberId) =>
      ClientRecordsOfProvider._(argument: (workspaceId, memberId), from: this);

  @override
  String toString() => r'clientRecordsOfProvider';
}

/// One record with the notes the reader may read.

@ProviderFor(clientRecord)
final clientRecordProvider = ClientRecordFamily._();

/// One record with the notes the reader may read.

final class ClientRecordProvider
    extends
        $FunctionalProvider<
          AsyncValue<ClientRecord>,
          ClientRecord,
          FutureOr<ClientRecord>
        >
    with $FutureModifier<ClientRecord>, $FutureProvider<ClientRecord> {
  /// One record with the notes the reader may read.
  ClientRecordProvider._({
    required ClientRecordFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientRecordProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordHash();

  @override
  String toString() {
    return r'clientRecordProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<ClientRecord> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ClientRecord> create(Ref ref) {
    final argument = this.argument as (String, String);
    return clientRecord(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ClientRecordProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordHash() => r'8a448ac8d5503f86890e2addc7fc2a6c1c4977ab';

/// One record with the notes the reader may read.

final class ClientRecordFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ClientRecord>, (String, String)> {
  ClientRecordFamily._()
    : super(
        retry: _noRetry,
        name: r'clientRecordProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One record with the notes the reader may read.

  ClientRecordProvider call(String workspaceId, String recordId) =>
      ClientRecordProvider._(argument: (workspaceId, recordId), from: this);

  @override
  String toString() => r'clientRecordProvider';
}

/// Every version of one customer's consents.

@ProviderFor(clientConsentsOf)
final clientConsentsOfProvider = ClientConsentsOfFamily._();

/// Every version of one customer's consents.

final class ClientConsentsOfProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ClientConsent>>,
          List<ClientConsent>,
          FutureOr<List<ClientConsent>>
        >
    with
        $FutureModifier<List<ClientConsent>>,
        $FutureProvider<List<ClientConsent>> {
  /// Every version of one customer's consents.
  ClientConsentsOfProvider._({
    required ClientConsentsOfFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientConsentsOfProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientConsentsOfHash();

  @override
  String toString() {
    return r'clientConsentsOfProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<ClientConsent>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ClientConsent>> create(Ref ref) {
    final argument = this.argument as (String, String);
    return clientConsentsOf(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is ClientConsentsOfProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientConsentsOfHash() => r'58b74d5127e4355cff7168bb6778fb9d63cccbb5';

/// Every version of one customer's consents.

final class ClientConsentsOfFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<ClientConsent>>,
          (String, String)
        > {
  ClientConsentsOfFamily._()
    : super(
        retry: _noRetry,
        name: r'clientConsentsOfProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Every version of one customer's consents.

  ClientConsentsOfProvider call(String workspaceId, String memberId) =>
      ClientConsentsOfProvider._(argument: (workspaceId, memberId), from: this);

  @override
  String toString() => r'clientConsentsOfProvider';
}

/// The names of the business's people as the app shows them to this person, for the client of a read: wired by the app,
/// empty without it, so that a client is then named by a neutral word.

@ProviderFor(clientRecordNames)
final clientRecordNamesProvider = ClientRecordNamesProvider._();

/// The names of the business's people as the app shows them to this person, for the client of a read: wired by the app,
/// empty without it, so that a client is then named by a neutral word.

final class ClientRecordNamesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          AsyncValue<Map<String, String>>,
          AsyncValue<Map<String, String>>
        >
    with $Provider<AsyncValue<Map<String, String>>> {
  /// The names of the business's people as the app shows them to this person, for the client of a read: wired by the app,
  /// empty without it, so that a client is then named by a neutral word.
  ClientRecordNamesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'clientRecordNamesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$clientRecordNamesHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<Map<String, String>>> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AsyncValue<Map<String, String>> create(Ref ref) {
    return clientRecordNames(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<Map<String, String>> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<Map<String, String>>>(
        value,
      ),
    );
  }
}

String _$clientRecordNamesHash() => r'107440624efd50b40fe7387ac3efe2934cc9bf27';

/// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.

@ProviderFor(ClientRecordReads)
final clientRecordReadsProvider = ClientRecordReadsFamily._();

/// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.
final class ClientRecordReadsProvider
    extends $AsyncNotifierProvider<ClientRecordReads, ClientRecordReadsShown> {
  /// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.
  ClientRecordReadsProvider._({
    required ClientRecordReadsFamily super.from,
    required (String, ClientRecordReadsBy, String) super.argument,
  }) : super(
         retry: _noRetry,
         name: r'clientRecordReadsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$clientRecordReadsHash();

  @override
  String toString() {
    return r'clientRecordReadsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  ClientRecordReads create() => ClientRecordReads();

  @override
  bool operator ==(Object other) {
    return other is ClientRecordReadsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$clientRecordReadsHash() => r'5b2479afef7be1f9eb3c884fe9f61d4b1ca176a6';

/// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.

final class ClientRecordReadsFamily extends $Family
    with
        $ClassFamilyOverride<
          ClientRecordReads,
          AsyncValue<ClientRecordReadsShown>,
          ClientRecordReadsShown,
          FutureOr<ClientRecordReadsShown>,
          (String, ClientRecordReadsBy, String)
        > {
  ClientRecordReadsFamily._()
    : super(
        retry: _noRetry,
        name: r'clientRecordReadsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.

  ClientRecordReadsProvider call(
    String workspaceId,
    ClientRecordReadsBy by,
    String id,
  ) => ClientRecordReadsProvider._(argument: (workspaceId, by, id), from: this);

  @override
  String toString() => r'clientRecordReadsProvider';
}

/// Who read the record of a client, or what a reader read: asked when the person opens the list, a page at a time.

abstract class _$ClientRecordReads
    extends $AsyncNotifier<ClientRecordReadsShown> {
  late final _$args = ref.$arg as (String, ClientRecordReadsBy, String);
  String get workspaceId => _$args.$1;
  ClientRecordReadsBy get by => _$args.$2;
  String get id => _$args.$3;

  FutureOr<ClientRecordReadsShown> build(
    String workspaceId,
    ClientRecordReadsBy by,
    String id,
  );
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref =
        this.ref
            as $Ref<AsyncValue<ClientRecordReadsShown>, ClientRecordReadsShown>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<
                AsyncValue<ClientRecordReadsShown>,
                ClientRecordReadsShown
              >,
              AsyncValue<ClientRecordReadsShown>,
              Object?,
              Object?
            >;
    return element.handleCreate(
      ref,
      () => build(_$args.$1, _$args.$2, _$args.$3),
    );
  }
}
