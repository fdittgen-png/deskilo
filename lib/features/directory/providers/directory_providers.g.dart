// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'directory_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #1847 — participant actions: register an installation, ask to join.

@ProviderFor(directoryActions)
final directoryActionsProvider = DirectoryActionsProvider._();

/// #1847 — participant actions: register an installation, ask to join.

final class DirectoryActionsProvider
    extends
        $FunctionalProvider<
          DirectoryActions,
          DirectoryActions,
          DirectoryActions
        >
    with $Provider<DirectoryActions> {
  /// #1847 — participant actions: register an installation, ask to join.
  DirectoryActionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'directoryActionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$directoryActionsHash();

  @$internal
  @override
  $ProviderElement<DirectoryActions> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  DirectoryActions create(Ref ref) {
    return directoryActions(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DirectoryActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DirectoryActions>(value),
    );
  }
}

String _$directoryActionsHash() => r'e79574581405b2df4c652b54eed0544eef6b95da';

/// #1847 — the owner's publication editor (management) of [workspace].

@ProviderFor(publicationActions)
final publicationActionsProvider = PublicationActionsFamily._();

/// #1847 — the owner's publication editor (management) of [workspace].

final class PublicationActionsProvider
    extends
        $FunctionalProvider<
          PublicationActions,
          PublicationActions,
          PublicationActions
        >
    with $Provider<PublicationActions> {
  /// #1847 — the owner's publication editor (management) of [workspace].
  PublicationActionsProvider._({
    required PublicationActionsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'publicationActionsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$publicationActionsHash();

  @override
  String toString() {
    return r'publicationActionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<PublicationActions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PublicationActions create(Ref ref) {
    final argument = this.argument as String;
    return publicationActions(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PublicationActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PublicationActions>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PublicationActionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$publicationActionsHash() =>
    r'1d4e167faf3b8ababd9e7c626c4654d40be08ca9';

/// #1847 — the owner's publication editor (management) of [workspace].

final class PublicationActionsFamily extends $Family
    with $FunctionalFamilyOverride<PublicationActions, String> {
  PublicationActionsFamily._()
    : super(
        retry: null,
        name: r'publicationActionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #1847 — the owner's publication editor (management) of [workspace].

  PublicationActionsProvider call(String workspace) =>
      PublicationActionsProvider._(argument: workspace, from: this);

  @override
  String toString() => r'publicationActionsProvider';
}

@ProviderFor(accountContactActions)
final accountContactActionsProvider = AccountContactActionsFamily._();

final class AccountContactActionsProvider
    extends
        $FunctionalProvider<
          AccountContactActions,
          AccountContactActions,
          AccountContactActions
        >
    with $Provider<AccountContactActions> {
  AccountContactActionsProvider._({
    required AccountContactActionsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'accountContactActionsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$accountContactActionsHash();

  @override
  String toString() {
    return r'accountContactActionsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AccountContactActions> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AccountContactActions create(Ref ref) {
    final argument = this.argument as String;
    return accountContactActions(ref, source: argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AccountContactActions value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AccountContactActions>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AccountContactActionsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$accountContactActionsHash() =>
    r'82d2eb586880a9cc1649f3c4dd9dc73359fcbdf1';

final class AccountContactActionsFamily extends $Family
    with $FunctionalFamilyOverride<AccountContactActions, String> {
  AccountContactActionsFamily._()
    : super(
        retry: null,
        name: r'accountContactActionsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AccountContactActionsProvider call({String source = ''}) =>
      AccountContactActionsProvider._(argument: source, from: this);

  @override
  String toString() => r'accountContactActionsProvider';
}

/// #1847 — anonymous discovery. Holds publishable keys and no session:
/// the provider does not even watch the auth state.
///
/// #2561 L3 — the directory is the one the installation declares
/// ([directoryHomeProvider]); this device's own server is listed beside it.
///
/// #2555 — both come from the personal client alone: selecting a workspace
/// on another host never changes the source list.

@ProviderFor(publicDiscoveryRepository)
final publicDiscoveryRepositoryProvider = PublicDiscoveryRepositoryProvider._();

/// #1847 — anonymous discovery. Holds publishable keys and no session:
/// the provider does not even watch the auth state.
///
/// #2561 L3 — the directory is the one the installation declares
/// ([directoryHomeProvider]); this device's own server is listed beside it.
///
/// #2555 — both come from the personal client alone: selecting a workspace
/// on another host never changes the source list.

final class PublicDiscoveryRepositoryProvider
    extends
        $FunctionalProvider<
          PublicDiscoveryRepository,
          PublicDiscoveryRepository,
          PublicDiscoveryRepository
        >
    with $Provider<PublicDiscoveryRepository> {
  /// #1847 — anonymous discovery. Holds publishable keys and no session:
  /// the provider does not even watch the auth state.
  ///
  /// #2561 L3 — the directory is the one the installation declares
  /// ([directoryHomeProvider]); this device's own server is listed beside it.
  ///
  /// #2555 — both come from the personal client alone: selecting a workspace
  /// on another host never changes the source list.
  PublicDiscoveryRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'publicDiscoveryRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$publicDiscoveryRepositoryHash();

  @$internal
  @override
  $ProviderElement<PublicDiscoveryRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PublicDiscoveryRepository create(Ref ref) {
    return publicDiscoveryRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PublicDiscoveryRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PublicDiscoveryRepository>(value),
    );
  }
}

String _$publicDiscoveryRepositoryHash() =>
    r'd3d565b67624d4aac659add3f015ee3b72a068ec';

/// The public page of [workspace], on the server the business lives on.

@ProviderFor(publicationRepository)
final publicationRepositoryProvider = PublicationRepositoryFamily._();

/// The public page of [workspace], on the server the business lives on.

final class PublicationRepositoryProvider
    extends
        $FunctionalProvider<
          PublicationRepository,
          PublicationRepository,
          PublicationRepository
        >
    with $Provider<PublicationRepository> {
  /// The public page of [workspace], on the server the business lives on.
  PublicationRepositoryProvider._({
    required PublicationRepositoryFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'publicationRepositoryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$publicationRepositoryHash();

  @override
  String toString() {
    return r'publicationRepositoryProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<PublicationRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PublicationRepository create(Ref ref) {
    final argument = this.argument as String;
    return publicationRepository(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PublicationRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PublicationRepository>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is PublicationRepositoryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$publicationRepositoryHash() =>
    r'19b3e78a15bdbc96321c7f5a20eb4dd10b9fe4bd';

/// The public page of [workspace], on the server the business lives on.

final class PublicationRepositoryFamily extends $Family
    with $FunctionalFamilyOverride<PublicationRepository, String> {
  PublicationRepositoryFamily._()
    : super(
        retry: null,
        name: r'publicationRepositoryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The public page of [workspace], on the server the business lives on.

  PublicationRepositoryProvider call(String workspace) =>
      PublicationRepositoryProvider._(argument: workspace, from: this);

  @override
  String toString() => r'publicationRepositoryProvider';
}

@ProviderFor(directoryParticipantRepository)
final directoryParticipantRepositoryProvider =
    DirectoryParticipantRepositoryProvider._();

final class DirectoryParticipantRepositoryProvider
    extends
        $FunctionalProvider<
          DirectoryParticipantRepository,
          DirectoryParticipantRepository,
          DirectoryParticipantRepository
        >
    with $Provider<DirectoryParticipantRepository> {
  DirectoryParticipantRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'directoryParticipantRepositoryProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$directoryParticipantRepositoryHash();

  @$internal
  @override
  $ProviderElement<DirectoryParticipantRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  DirectoryParticipantRepository create(Ref ref) {
    return directoryParticipantRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(DirectoryParticipantRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<DirectoryParticipantRepository>(
        value,
      ),
    );
  }
}

String _$directoryParticipantRepositoryHash() =>
    r'15d6c9259a32f0715ec10b8bc7b58b627b55be5a';

/// #1847 — the card as its installation publishes it now; null once it is
/// withdrawn. Keyed by the card's identity on its own installation.

@ProviderFor(publicWorkspaceDetail)
final publicWorkspaceDetailProvider = PublicWorkspaceDetailFamily._();

/// #1847 — the card as its installation publishes it now; null once it is
/// withdrawn. Keyed by the card's identity on its own installation.

final class PublicWorkspaceDetailProvider
    extends
        $FunctionalProvider<
          AsyncValue<PublicWorkspace?>,
          PublicWorkspace?,
          FutureOr<PublicWorkspace?>
        >
    with $FutureModifier<PublicWorkspace?>, $FutureProvider<PublicWorkspace?> {
  /// #1847 — the card as its installation publishes it now; null once it is
  /// withdrawn. Keyed by the card's identity on its own installation.
  PublicWorkspaceDetailProvider._({
    required PublicWorkspaceDetailFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: null,
         name: r'publicWorkspaceDetailProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$publicWorkspaceDetailHash();

  @override
  String toString() {
    return r'publicWorkspaceDetailProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PublicWorkspace?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PublicWorkspace?> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return publicWorkspaceDetail(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is PublicWorkspaceDetailProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$publicWorkspaceDetailHash() =>
    r'd4a5deff534e77a1bacdab1dabf5d310bba8733b';

/// #1847 — the card as its installation publishes it now; null once it is
/// withdrawn. Keyed by the card's identity on its own installation.

final class PublicWorkspaceDetailFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<PublicWorkspace?>,
          (String, String, String)
        > {
  PublicWorkspaceDetailFamily._()
    : super(
        retry: null,
        name: r'publicWorkspaceDetailProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #1847 — the card as its installation publishes it now; null once it is
  /// withdrawn. Keyed by the card's identity on its own installation.

  PublicWorkspaceDetailProvider call(String source, String key, String id) =>
      PublicWorkspaceDetailProvider._(argument: (source, key, id), from: this);

  @override
  String toString() => r'publicWorkspaceDetailProvider';
}

/// #4992 -- the place an address names (its source and id): found, no longer listed, or on a source the directory no
/// longer names. The address carries no key; the source's is found among the directory's sources.

@ProviderFor(placeAtAddress)
final placeAtAddressProvider = PlaceAtAddressFamily._();

/// #4992 -- the place an address names (its source and id): found, no longer listed, or on a source the directory no
/// longer names. The address carries no key; the source's is found among the directory's sources.

final class PlaceAtAddressProvider
    extends
        $FunctionalProvider<
          AsyncValue<PlaceAtAddress>,
          PlaceAtAddress,
          FutureOr<PlaceAtAddress>
        >
    with $FutureModifier<PlaceAtAddress>, $FutureProvider<PlaceAtAddress> {
  /// #4992 -- the place an address names (its source and id): found, no longer listed, or on a source the directory no
  /// longer names. The address carries no key; the source's is found among the directory's sources.
  PlaceAtAddressProvider._({
    required PlaceAtAddressFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'placeAtAddressProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$placeAtAddressHash();

  @override
  String toString() {
    return r'placeAtAddressProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PlaceAtAddress> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PlaceAtAddress> create(Ref ref) {
    final argument = this.argument as (String, String);
    return placeAtAddress(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is PlaceAtAddressProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$placeAtAddressHash() => r'c831f9b021dbd7376c993bec840afdd84af259df';

/// #4992 -- the place an address names (its source and id): found, no longer listed, or on a source the directory no
/// longer names. The address carries no key; the source's is found among the directory's sources.

final class PlaceAtAddressFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<PlaceAtAddress>, (String, String)> {
  PlaceAtAddressFamily._()
    : super(
        retry: null,
        name: r'placeAtAddressProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #4992 -- the place an address names (its source and id): found, no longer listed, or on a source the directory no
  /// longer names. The address carries no key; the source's is found among the directory's sources.

  PlaceAtAddressProvider call(String source, String id) =>
      PlaceAtAddressProvider._(argument: (source, id), from: this);

  @override
  String toString() => r'placeAtAddressProvider';
}

@ProviderFor(accountContactRepository)
final accountContactRepositoryProvider = AccountContactRepositoryFamily._();

final class AccountContactRepositoryProvider
    extends
        $FunctionalProvider<
          AccountContactRepository,
          AccountContactRepository,
          AccountContactRepository
        >
    with $Provider<AccountContactRepository> {
  AccountContactRepositoryProvider._({
    required AccountContactRepositoryFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'accountContactRepositoryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$accountContactRepositoryHash();

  @override
  String toString() {
    return r'accountContactRepositoryProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<AccountContactRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  AccountContactRepository create(Ref ref) {
    final argument = this.argument as String;
    return accountContactRepository(ref, source: argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AccountContactRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AccountContactRepository>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AccountContactRepositoryProvider &&
        other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$accountContactRepositoryHash() =>
    r'63719b795df4fc914bf7f9aa4d309db806307614';

final class AccountContactRepositoryFamily extends $Family
    with $FunctionalFamilyOverride<AccountContactRepository, String> {
  AccountContactRepositoryFamily._()
    : super(
        retry: null,
        name: r'accountContactRepositoryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AccountContactRepositoryProvider call({String source = ''}) =>
      AccountContactRepositoryProvider._(argument: source, from: this);

  @override
  String toString() => r'accountContactRepositoryProvider';
}

@ProviderFor(contactAvailability)
final contactAvailabilityProvider = ContactAvailabilityFamily._();

final class ContactAvailabilityProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  ContactAvailabilityProvider._({
    required ContactAvailabilityFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'contactAvailabilityProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$contactAvailabilityHash();

  @override
  String toString() {
    return r'contactAvailabilityProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    final argument = this.argument as String;
    return contactAvailability(ref, source: argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ContactAvailabilityProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$contactAvailabilityHash() =>
    r'b4c892f08c92389faa818ebe5e1423e7b4740373';

final class ContactAvailabilityFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<bool>, String> {
  ContactAvailabilityFamily._()
    : super(
        retry: null,
        name: r'contactAvailabilityProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  ContactAvailabilityProvider call({String source = ''}) =>
      ContactAvailabilityProvider._(argument: source, from: this);

  @override
  String toString() => r'contactAvailabilityProvider';
}

/// Whether I am shown as an administrator of [workspace], asked on its own server.

@ProviderFor(adminVisibility)
final adminVisibilityProvider = AdminVisibilityFamily._();

/// Whether I am shown as an administrator of [workspace], asked on its own server.

final class AdminVisibilityProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// Whether I am shown as an administrator of [workspace], asked on its own server.
  AdminVisibilityProvider._({
    required AdminVisibilityFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'adminVisibilityProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$adminVisibilityHash();

  @override
  String toString() {
    return r'adminVisibilityProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    final argument = this.argument as String;
    return adminVisibility(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is AdminVisibilityProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$adminVisibilityHash() => r'f6c4d920cec149b791a73266a88ac50a2dd87133';

/// Whether I am shown as an administrator of [workspace], asked on its own server.

final class AdminVisibilityFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<bool>, String> {
  AdminVisibilityFamily._()
    : super(
        retry: null,
        name: r'adminVisibilityProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Whether I am shown as an administrator of [workspace], asked on its own server.

  AdminVisibilityProvider call(String workspace) =>
      AdminVisibilityProvider._(argument: workspace, from: this);

  @override
  String toString() => r'adminVisibilityProvider';
}

/// Whether [member] of the open business is employed there, asked on the server of that business.

@ProviderFor(employmentStatus)
final employmentStatusProvider = EmploymentStatusFamily._();

/// Whether [member] of the open business is employed there, asked on the server of that business.

final class EmploymentStatusProvider
    extends $FunctionalProvider<AsyncValue<bool>, bool, FutureOr<bool>>
    with $FutureModifier<bool>, $FutureProvider<bool> {
  /// Whether [member] of the open business is employed there, asked on the server of that business.
  EmploymentStatusProvider._({
    required EmploymentStatusFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'employmentStatusProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$employmentStatusHash();

  @override
  String toString() {
    return r'employmentStatusProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<bool> create(Ref ref) {
    final argument = this.argument as String;
    return employmentStatus(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is EmploymentStatusProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$employmentStatusHash() => r'39fec3f39014e0d130e01f3d2350c15be282a042';

/// Whether [member] of the open business is employed there, asked on the server of that business.

final class EmploymentStatusFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<bool>, String> {
  EmploymentStatusFamily._()
    : super(
        retry: null,
        name: r'employmentStatusProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Whether [member] of the open business is employed there, asked on the server of that business.

  EmploymentStatusProvider call(String member) =>
      EmploymentStatusProvider._(argument: member, from: this);

  @override
  String toString() => r'employmentStatusProvider';
}

@ProviderFor(accountContacts)
final accountContactsProvider = AccountContactsFamily._();

final class AccountContactsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AccountPersonRow>>,
          List<AccountPersonRow>,
          FutureOr<List<AccountPersonRow>>
        >
    with
        $FutureModifier<List<AccountPersonRow>>,
        $FutureProvider<List<AccountPersonRow>> {
  AccountContactsProvider._({
    required AccountContactsFamily super.from,
    required (String, {String source, String? before}) super.argument,
  }) : super(
         retry: null,
         name: r'accountContactsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$accountContactsHash();

  @override
  String toString() {
    return r'accountContactsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<AccountPersonRow>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<AccountPersonRow>> create(Ref ref) {
    final argument = this.argument as (String, {String source, String? before});
    return accountContacts(
      ref,
      argument.$1,
      source: argument.source,
      before: argument.before,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AccountContactsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$accountContactsHash() => r'42bf621f66ceb31c87af29fd9f37da4ed843a465';

final class AccountContactsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<AccountPersonRow>>,
          (String, {String source, String? before})
        > {
  AccountContactsFamily._()
    : super(
        retry: null,
        name: r'accountContactsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AccountContactsProvider call(
    String query, {
    String source = '',
    String? before,
  }) => AccountContactsProvider._(
    argument: (query, source: source, before: before),
    from: this,
  );

  @override
  String toString() => r'accountContactsProvider';
}

/// Who I can write to, by shared workspace.

@ProviderFor(reachablePeople)
final reachablePeopleProvider = ReachablePeopleFamily._();

/// Who I can write to, by shared workspace.

final class ReachablePeopleProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<ReachablePerson>>,
          List<ReachablePerson>,
          FutureOr<List<ReachablePerson>>
        >
    with
        $FutureModifier<List<ReachablePerson>>,
        $FutureProvider<List<ReachablePerson>> {
  /// Who I can write to, by shared workspace.
  ReachablePeopleProvider._({
    required ReachablePeopleFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'reachablePeopleProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$reachablePeopleHash();

  @override
  String toString() {
    return r'reachablePeopleProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<ReachablePerson>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<ReachablePerson>> create(Ref ref) {
    final argument = this.argument as String;
    return reachablePeople(ref, source: argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReachablePeopleProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$reachablePeopleHash() => r'9df94db63163adfb87dc44f7c4fda5c3d08c21ca';

/// Who I can write to, by shared workspace.

final class ReachablePeopleFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<ReachablePerson>>, String> {
  ReachablePeopleFamily._()
    : super(
        retry: null,
        name: r'reachablePeopleProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Who I can write to, by shared workspace.

  ReachablePeopleProvider call({String source = ''}) =>
      ReachablePeopleProvider._(argument: source, from: this);

  @override
  String toString() => r'reachablePeopleProvider';
}

@ProviderFor(accountConversations)
final accountConversationsProvider = AccountConversationsFamily._();

final class AccountConversationsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<AccountConversationRow>>,
          List<AccountConversationRow>,
          FutureOr<List<AccountConversationRow>>
        >
    with
        $FutureModifier<List<AccountConversationRow>>,
        $FutureProvider<List<AccountConversationRow>> {
  AccountConversationsProvider._({
    required AccountConversationsFamily super.from,
    required ({String source, DateTime? beforeAt, String? beforeId})
    super.argument,
  }) : super(
         retry: null,
         name: r'accountConversationsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$accountConversationsHash();

  @override
  String toString() {
    return r'accountConversationsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<AccountConversationRow>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<AccountConversationRow>> create(Ref ref) {
    final argument =
        this.argument
            as ({String source, DateTime? beforeAt, String? beforeId});
    return accountConversations(
      ref,
      source: argument.source,
      beforeAt: argument.beforeAt,
      beforeId: argument.beforeId,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AccountConversationsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$accountConversationsHash() =>
    r'e45f57992be92c4d11688d970490dcb9984f841c';

final class AccountConversationsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<AccountConversationRow>>,
          ({String source, DateTime? beforeAt, String? beforeId})
        > {
  AccountConversationsFamily._()
    : super(
        retry: null,
        name: r'accountConversationsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AccountConversationsProvider call({
    String source = '',
    DateTime? beforeAt,
    String? beforeId,
  }) => AccountConversationsProvider._(
    argument: (source: source, beforeAt: beforeAt, beforeId: beforeId),
    from: this,
  );

  @override
  String toString() => r'accountConversationsProvider';
}

@ProviderFor(accountMessages)
final accountMessagesProvider = AccountMessagesFamily._();

final class AccountMessagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Map<String, dynamic>>>,
          List<Map<String, dynamic>>,
          FutureOr<List<Map<String, dynamic>>>
        >
    with
        $FutureModifier<List<Map<String, dynamic>>>,
        $FutureProvider<List<Map<String, dynamic>>> {
  AccountMessagesProvider._({
    required AccountMessagesFamily super.from,
    required (String, {String source, DateTime? beforeAt, String? beforeId})
    super.argument,
  }) : super(
         retry: null,
         name: r'accountMessagesProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$accountMessagesHash();

  @override
  String toString() {
    return r'accountMessagesProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<List<Map<String, dynamic>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Map<String, dynamic>>> create(Ref ref) {
    final argument =
        this.argument
            as (String, {String source, DateTime? beforeAt, String? beforeId});
    return accountMessages(
      ref,
      argument.$1,
      source: argument.source,
      beforeAt: argument.beforeAt,
      beforeId: argument.beforeId,
    );
  }

  @override
  bool operator ==(Object other) {
    return other is AccountMessagesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$accountMessagesHash() => r'2ce7aeef0640da257058d71b56906dd097a29ea7';

final class AccountMessagesFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<List<Map<String, dynamic>>>,
          (String, {String source, DateTime? beforeAt, String? beforeId})
        > {
  AccountMessagesFamily._()
    : super(
        retry: null,
        name: r'accountMessagesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  AccountMessagesProvider call(
    String conversation, {
    String source = '',
    DateTime? beforeAt,
    String? beforeId,
  }) => AccountMessagesProvider._(
    argument: (
      conversation,
      source: source,
      beforeAt: beforeAt,
      beforeId: beforeId,
    ),
    from: this,
  );

  @override
  String toString() => r'accountMessagesProvider';
}
