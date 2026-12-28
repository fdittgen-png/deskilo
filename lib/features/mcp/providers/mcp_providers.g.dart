// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'mcp_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(actionConfirmationRepository)
final actionConfirmationRepositoryProvider =
    ActionConfirmationRepositoryProvider._();

final class ActionConfirmationRepositoryProvider
    extends
        $FunctionalProvider<
          ActionConfirmationRepository,
          ActionConfirmationRepository,
          ActionConfirmationRepository
        >
    with $Provider<ActionConfirmationRepository> {
  ActionConfirmationRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'actionConfirmationRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$actionConfirmationRepositoryHash();

  @$internal
  @override
  $ProviderElement<ActionConfirmationRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ActionConfirmationRepository create(Ref ref) {
    return actionConfirmationRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ActionConfirmationRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ActionConfirmationRepository>(value),
    );
  }
}

String _$actionConfirmationRepositoryHash() =>
    r'd59840cddaeea797ef0076da85eb7071a1996bcb';

/// #1625 — the active backend's own repositories, as one target bundle.

@ProviderFor(activeMcpRepositories)
final activeMcpRepositoriesProvider = ActiveMcpRepositoriesProvider._();

/// #1625 — the active backend's own repositories, as one target bundle.

final class ActiveMcpRepositoriesProvider
    extends
        $FunctionalProvider<McpRepositories, McpRepositories, McpRepositories>
    with $Provider<McpRepositories> {
  /// #1625 — the active backend's own repositories, as one target bundle.
  ActiveMcpRepositoriesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeMcpRepositoriesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeMcpRepositoriesHash();

  @$internal
  @override
  $ProviderElement<McpRepositories> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  McpRepositories create(Ref ref) {
    return activeMcpRepositories(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(McpRepositories value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<McpRepositories>(value),
    );
  }
}

String _$activeMcpRepositoriesHash() =>
    r'5722dbfceda9fa47717c214551b1cf458f5e748e';

/// #1625 — one native client per verified installation + issuer + account
/// + purpose. The active backend borrows the app's session; a connected
/// installation runs through its own isolated record. A sign-in change
/// retires every client, with one outcome per target.

@ProviderFor(mcpClientRegistry)
final mcpClientRegistryProvider = McpClientRegistryProvider._();

/// #1625 — one native client per verified installation + issuer + account
/// + purpose. The active backend borrows the app's session; a connected
/// installation runs through its own isolated record. A sign-in change
/// retires every client, with one outcome per target.

final class McpClientRegistryProvider
    extends
        $FunctionalProvider<
          McpClientRegistry,
          McpClientRegistry,
          McpClientRegistry
        >
    with $Provider<McpClientRegistry> {
  /// #1625 — one native client per verified installation + issuer + account
  /// + purpose. The active backend borrows the app's session; a connected
  /// installation runs through its own isolated record. A sign-in change
  /// retires every client, with one outcome per target.
  McpClientRegistryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mcpClientRegistryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mcpClientRegistryHash();

  @$internal
  @override
  $ProviderElement<McpClientRegistry> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  McpClientRegistry create(Ref ref) {
    return mcpClientRegistry(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(McpClientRegistry value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<McpClientRegistry>(value),
    );
  }
}

String _$mcpClientRegistryHash() => r'4e50b3b676803187b35e2d8049b5a33c35e48f7b';

@ProviderFor(mcpCommands)
final mcpCommandsProvider = McpCommandsProvider._();

final class McpCommandsProvider
    extends $FunctionalProvider<McpCommands, McpCommands, McpCommands>
    with $Provider<McpCommands> {
  McpCommandsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mcpCommandsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mcpCommandsHash();

  @$internal
  @override
  $ProviderElement<McpCommands> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  McpCommands create(Ref ref) {
    return mcpCommands(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(McpCommands value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<McpCommands>(value),
    );
  }
}

String _$mcpCommandsHash() => r'a277b2b84ce6b90ba91763d6233cec4e4927aaf8';

/// #1625 — the active backend as a verified target: the installation id
/// its own server answers for the signed-in account. Registered in the
/// registry before anything is asked of it.

@ProviderFor(activeMcpTarget)
final activeMcpTargetProvider = ActiveMcpTargetProvider._();

/// #1625 — the active backend as a verified target: the installation id
/// its own server answers for the signed-in account. Registered in the
/// registry before anything is asked of it.

final class ActiveMcpTargetProvider
    extends
        $FunctionalProvider<
          AsyncValue<VerifiedMcpTarget>,
          VerifiedMcpTarget,
          FutureOr<VerifiedMcpTarget>
        >
    with
        $FutureModifier<VerifiedMcpTarget>,
        $FutureProvider<VerifiedMcpTarget> {
  /// #1625 — the active backend as a verified target: the installation id
  /// its own server answers for the signed-in account. Registered in the
  /// registry before anything is asked of it.
  ActiveMcpTargetProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeMcpTargetProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeMcpTargetHash();

  @$internal
  @override
  $FutureProviderElement<VerifiedMcpTarget> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<VerifiedMcpTarget> create(Ref ref) {
    return activeMcpTarget(ref);
  }
}

String _$activeMcpTargetHash() => r'111e813975fe7c63466273871c954218b221b4de';

/// One confirmation, as the server answers it now.

@ProviderFor(confirmationAnswers)
final confirmationAnswersProvider = ConfirmationAnswersProvider._();

/// One confirmation, as the server answers it now.

final class ConfirmationAnswersProvider
    extends
        $FunctionalProvider<
          ConfirmationAnswers,
          ConfirmationAnswers,
          ConfirmationAnswers
        >
    with $Provider<ConfirmationAnswers> {
  /// One confirmation, as the server answers it now.
  ConfirmationAnswersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'confirmationAnswersProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$confirmationAnswersHash();

  @$internal
  @override
  $ProviderElement<ConfirmationAnswers> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  ConfirmationAnswers create(Ref ref) {
    return confirmationAnswers(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConfirmationAnswers value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConfirmationAnswers>(value),
    );
  }
}

String _$confirmationAnswersHash() =>
    r'7c4e8ac50effea2d2b70aa7c550c90d7ed5f574a';

/// #1625 — read through the active target's confirmation client; an
/// answer for another confirmation is refused, not shown, and one that
/// arrives after a switch or sign-out is discarded.

@ProviderFor(actionConfirmation)
final actionConfirmationProvider = ActionConfirmationFamily._();

/// #1625 — read through the active target's confirmation client; an
/// answer for another confirmation is refused, not shown, and one that
/// arrives after a switch or sign-out is discarded.

final class ActionConfirmationProvider
    extends
        $FunctionalProvider<
          AsyncValue<ActionConfirmation>,
          ActionConfirmation,
          FutureOr<ActionConfirmation>
        >
    with
        $FutureModifier<ActionConfirmation>,
        $FutureProvider<ActionConfirmation> {
  /// #1625 — read through the active target's confirmation client; an
  /// answer for another confirmation is refused, not shown, and one that
  /// arrives after a switch or sign-out is discarded.
  ActionConfirmationProvider._({
    required ActionConfirmationFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'actionConfirmationProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$actionConfirmationHash();

  @override
  String toString() {
    return r'actionConfirmationProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<ActionConfirmation> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<ActionConfirmation> create(Ref ref) {
    final argument = this.argument as String;
    return actionConfirmation(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ActionConfirmationProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$actionConfirmationHash() =>
    r'6e33c5a54810ac2dbf1a06a97accea7c9e0f4de2';

/// #1625 — read through the active target's confirmation client; an
/// answer for another confirmation is refused, not shown, and one that
/// arrives after a switch or sign-out is discarded.

final class ActionConfirmationFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<ActionConfirmation>, String> {
  ActionConfirmationFamily._()
    : super(
        retry: null,
        name: r'actionConfirmationProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #1625 — read through the active target's confirmation client; an
  /// answer for another confirmation is refused, not shown, and one that
  /// arrives after a switch or sign-out is discarded.

  ActionConfirmationProvider call(String id) =>
      ActionConfirmationProvider._(argument: id, from: this);

  @override
  String toString() => r'actionConfirmationProvider';
}

/// #1615 — the consent RPCs and Auth's OAuth consent API.

@ProviderFor(mcpConnectionRepository)
final mcpConnectionRepositoryProvider = McpConnectionRepositoryProvider._();

/// #1615 — the consent RPCs and Auth's OAuth consent API.

final class McpConnectionRepositoryProvider
    extends
        $FunctionalProvider<
          McpConnectionRepository,
          McpConnectionRepository,
          McpConnectionRepository
        >
    with $Provider<McpConnectionRepository> {
  /// #1615 — the consent RPCs and Auth's OAuth consent API.
  McpConnectionRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mcpConnectionRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mcpConnectionRepositoryHash();

  @$internal
  @override
  $ProviderElement<McpConnectionRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  McpConnectionRepository create(Ref ref) {
    return mcpConnectionRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(McpConnectionRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<McpConnectionRepository>(value),
    );
  }
}

String _$mcpConnectionRepositoryHash() =>
    r'72a84f1ce7f1d052ff58e129b3b6ee1ed133f1d1';

@ProviderFor(connectAssistant)
final connectAssistantProvider = ConnectAssistantProvider._();

final class ConnectAssistantProvider
    extends
        $FunctionalProvider<
          ConnectAssistant,
          ConnectAssistant,
          ConnectAssistant
        >
    with $Provider<ConnectAssistant> {
  ConnectAssistantProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectAssistantProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectAssistantHash();

  @$internal
  @override
  $ProviderElement<ConnectAssistant> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  ConnectAssistant create(Ref ref) {
    return connectAssistant(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(ConnectAssistant value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<ConnectAssistant>(value),
    );
  }
}

String _$connectAssistantHash() => r'2722ab0c19acf4217ff56f224f06e336d95bbb87';

/// The pending request and what this person may offer, loaded together.

@ProviderFor(mcpConsent)
final mcpConsentProvider = McpConsentFamily._();

/// The pending request and what this person may offer, loaded together.

final class McpConsentProvider
    extends
        $FunctionalProvider<
          AsyncValue<({ConsentOptions options, AuthorizationRequest request})>,
          ({ConsentOptions options, AuthorizationRequest request}),
          FutureOr<({ConsentOptions options, AuthorizationRequest request})>
        >
    with
        $FutureModifier<
          ({ConsentOptions options, AuthorizationRequest request})
        >,
        $FutureProvider<
          ({ConsentOptions options, AuthorizationRequest request})
        > {
  /// The pending request and what this person may offer, loaded together.
  McpConsentProvider._({
    required McpConsentFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'mcpConsentProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$mcpConsentHash();

  @override
  String toString() {
    return r'mcpConsentProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<
    ({ConsentOptions options, AuthorizationRequest request})
  >
  $createElement($ProviderPointer pointer) => $FutureProviderElement(pointer);

  @override
  FutureOr<({ConsentOptions options, AuthorizationRequest request})> create(
    Ref ref,
  ) {
    final argument = this.argument as String;
    return mcpConsent(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is McpConsentProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$mcpConsentHash() => r'8397e62fedec824d23a62a1c325914f14232563d';

/// The pending request and what this person may offer, loaded together.

final class McpConsentFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<({ConsentOptions options, AuthorizationRequest request})>,
          String
        > {
  McpConsentFamily._()
    : super(
        retry: null,
        name: r'mcpConsentProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The pending request and what this person may offer, loaded together.

  McpConsentProvider call(String authorizationId) =>
      McpConsentProvider._(argument: authorizationId, from: this);

  @override
  String toString() => r'mcpConsentProvider';
}

/// The assistants this person connected to this database.

@ProviderFor(myMcpConnections)
final myMcpConnectionsProvider = MyMcpConnectionsProvider._();

/// The assistants this person connected to this database.

final class MyMcpConnectionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<McpConnectionInfo>>,
          List<McpConnectionInfo>,
          FutureOr<List<McpConnectionInfo>>
        >
    with
        $FutureModifier<List<McpConnectionInfo>>,
        $FutureProvider<List<McpConnectionInfo>> {
  /// The assistants this person connected to this database.
  MyMcpConnectionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myMcpConnectionsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myMcpConnectionsHash();

  @$internal
  @override
  $FutureProviderElement<List<McpConnectionInfo>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<McpConnectionInfo>> create(Ref ref) {
    return myMcpConnections(ref);
  }
}

String _$myMcpConnectionsHash() => r'd437b0beba6804db52282f00cbe5c46573d708de';

/// #1626/#1627 — owner policy and database eligibility review.

@ProviderFor(mcpAdminRepository)
final mcpAdminRepositoryProvider = McpAdminRepositoryProvider._();

/// #1626/#1627 — owner policy and database eligibility review.

final class McpAdminRepositoryProvider
    extends
        $FunctionalProvider<
          McpAdminRepository,
          McpAdminRepository,
          McpAdminRepository
        >
    with $Provider<McpAdminRepository> {
  /// #1626/#1627 — owner policy and database eligibility review.
  McpAdminRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mcpAdminRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mcpAdminRepositoryHash();

  @$internal
  @override
  $ProviderElement<McpAdminRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  McpAdminRepository create(Ref ref) {
    return mcpAdminRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(McpAdminRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<McpAdminRepository>(value),
    );
  }
}

String _$mcpAdminRepositoryHash() =>
    r'06d6295001f704a7847a0fd2cf5b13ebdef4bf27';

/// The owner's policy for one workspace, as the server holds it now.
/// #1625 — keyed by installation, account and workspace; an answer for
/// another workspace is refused, and one that arrives after the context
/// was switched, signed out of or revoked is discarded.

@ProviderFor(mcpPolicy)
final mcpPolicyProvider = McpPolicyFamily._();

/// The owner's policy for one workspace, as the server holds it now.
/// #1625 — keyed by installation, account and workspace; an answer for
/// another workspace is refused, and one that arrives after the context
/// was switched, signed out of or revoked is discarded.

final class McpPolicyProvider
    extends
        $FunctionalProvider<
          AsyncValue<McpPolicy>,
          McpPolicy,
          FutureOr<McpPolicy>
        >
    with $FutureModifier<McpPolicy>, $FutureProvider<McpPolicy> {
  /// The owner's policy for one workspace, as the server holds it now.
  /// #1625 — keyed by installation, account and workspace; an answer for
  /// another workspace is refused, and one that arrives after the context
  /// was switched, signed out of or revoked is discarded.
  McpPolicyProvider._({
    required McpPolicyFamily super.from,
    required McpContextRef super.argument,
  }) : super(
         retry: null,
         name: r'mcpPolicyProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$mcpPolicyHash();

  @override
  String toString() {
    return r'mcpPolicyProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<McpPolicy> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<McpPolicy> create(Ref ref) {
    final argument = this.argument as McpContextRef;
    return mcpPolicy(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is McpPolicyProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$mcpPolicyHash() => r'169d22cec9725ca611ef0064fb5e6a8d2a59b40a';

/// The owner's policy for one workspace, as the server holds it now.
/// #1625 — keyed by installation, account and workspace; an answer for
/// another workspace is refused, and one that arrives after the context
/// was switched, signed out of or revoked is discarded.

final class McpPolicyFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<McpPolicy>, McpContextRef> {
  McpPolicyFamily._()
    : super(
        retry: null,
        name: r'mcpPolicyProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The owner's policy for one workspace, as the server holds it now.
  /// #1625 — keyed by installation, account and workspace; an answer for
  /// another workspace is refused, and one that arrives after the context
  /// was switched, signed out of or revoked is discarded.

  McpPolicyProvider call(McpContextRef context) =>
      McpPolicyProvider._(argument: context, from: this);

  @override
  String toString() => r'mcpPolicyProvider';
}

/// #1625 — the six separate facts for one person on one workspace. Whether it
/// shares a read depends on the active target, so it is held until that is known.

@ProviderFor(mcpAccessStatus)
final mcpAccessStatusProvider = McpAccessStatusFamily._();

/// #1625 — the six separate facts for one person on one workspace. Whether it
/// shares a read depends on the active target, so it is held until that is known.

final class McpAccessStatusProvider
    extends
        $FunctionalProvider<
          AsyncValue<McpAccessStatus>,
          McpAccessStatus,
          FutureOr<McpAccessStatus>
        >
    with $FutureModifier<McpAccessStatus>, $FutureProvider<McpAccessStatus> {
  /// #1625 — the six separate facts for one person on one workspace. Whether it
  /// shares a read depends on the active target, so it is held until that is known.
  McpAccessStatusProvider._({
    required McpAccessStatusFamily super.from,
    required McpContextRef super.argument,
  }) : super(
         retry: null,
         name: r'mcpAccessStatusProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$mcpAccessStatusHash();

  @override
  String toString() {
    return r'mcpAccessStatusProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<McpAccessStatus> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<McpAccessStatus> create(Ref ref) {
    final argument = this.argument as McpContextRef;
    return mcpAccessStatus(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is McpAccessStatusProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$mcpAccessStatusHash() => r'541e3e6a4ce3a003000e0663affa3777e049247b';

/// #1625 — the six separate facts for one person on one workspace. Whether it
/// shares a read depends on the active target, so it is held until that is known.

final class McpAccessStatusFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<McpAccessStatus>, McpContextRef> {
  McpAccessStatusFamily._()
    : super(
        retry: null,
        name: r'mcpAccessStatusProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #1625 — the six separate facts for one person on one workspace. Whether it
  /// shares a read depends on the active target, so it is held until that is known.

  McpAccessStatusProvider call(McpContextRef context) =>
      McpAccessStatusProvider._(argument: context, from: this);

  @override
  String toString() => r'mcpAccessStatusProvider';
}

/// #1625 — the selected workspace on the active installation, captured as
/// a context; null while no workspace is selected.

@ProviderFor(currentMcpContext)
final currentMcpContextProvider = CurrentMcpContextProvider._();

/// #1625 — the selected workspace on the active installation, captured as
/// a context; null while no workspace is selected.

final class CurrentMcpContextProvider
    extends
        $FunctionalProvider<
          AsyncValue<McpContextRef?>,
          McpContextRef?,
          FutureOr<McpContextRef?>
        >
    with $FutureModifier<McpContextRef?>, $FutureProvider<McpContextRef?> {
  /// #1625 — the selected workspace on the active installation, captured as
  /// a context; null while no workspace is selected.
  CurrentMcpContextProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'currentMcpContextProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$currentMcpContextHash();

  @$internal
  @override
  $FutureProviderElement<McpContextRef?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<McpContextRef?> create(Ref ref) {
    return currentMcpContext(ref);
  }
}

String _$currentMcpContextHash() => r'74ec94b577a04292f35a690ede6ee71e107bf8e4';

/// #1625 — a read-only overview of the other installations this account
/// connected. Each is registered and asked through its own client; one
/// that fails reads `unavailable` and hides none of the others.

@ProviderFor(connectedMcpOverview)
final connectedMcpOverviewProvider = ConnectedMcpOverviewProvider._();

/// #1625 — a read-only overview of the other installations this account
/// connected. Each is registered and asked through its own client; one
/// that fails reads `unavailable` and hides none of the others.

final class ConnectedMcpOverviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<McpInstanceStatus>>,
          List<McpInstanceStatus>,
          FutureOr<List<McpInstanceStatus>>
        >
    with
        $FutureModifier<List<McpInstanceStatus>>,
        $FutureProvider<List<McpInstanceStatus>> {
  /// #1625 — a read-only overview of the other installations this account
  /// connected. Each is registered and asked through its own client; one
  /// that fails reads `unavailable` and hides none of the others.
  ConnectedMcpOverviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'connectedMcpOverviewProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$connectedMcpOverviewHash();

  @$internal
  @override
  $FutureProviderElement<List<McpInstanceStatus>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<McpInstanceStatus>> create(Ref ref) {
    return connectedMcpOverview(ref);
  }
}

String _$connectedMcpOverviewHash() =>
    r'f482ffe8e2523403a681f5c3b6820b5481d8599d';

/// #1630 — the workspace's assistant usage over 30 days, counts only.
/// An answer for another workspace is refused, not shown.

@ProviderFor(mcpWorkspaceUsage)
final mcpWorkspaceUsageProvider = McpWorkspaceUsageFamily._();

/// #1630 — the workspace's assistant usage over 30 days, counts only.
/// An answer for another workspace is refused, not shown.

final class McpWorkspaceUsageProvider
    extends
        $FunctionalProvider<
          AsyncValue<McpWorkspaceUsage>,
          McpWorkspaceUsage,
          FutureOr<McpWorkspaceUsage>
        >
    with
        $FutureModifier<McpWorkspaceUsage>,
        $FutureProvider<McpWorkspaceUsage> {
  /// #1630 — the workspace's assistant usage over 30 days, counts only.
  /// An answer for another workspace is refused, not shown.
  McpWorkspaceUsageProvider._({
    required McpWorkspaceUsageFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'mcpWorkspaceUsageProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$mcpWorkspaceUsageHash();

  @override
  String toString() {
    return r'mcpWorkspaceUsageProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<McpWorkspaceUsage> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<McpWorkspaceUsage> create(Ref ref) {
    final argument = this.argument as String;
    return mcpWorkspaceUsage(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is McpWorkspaceUsageProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$mcpWorkspaceUsageHash() => r'c4e7b93ab6adddb709f87f23dba15e3f52657ba4';

/// #1630 — the workspace's assistant usage over 30 days, counts only.
/// An answer for another workspace is refused, not shown.

final class McpWorkspaceUsageFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<McpWorkspaceUsage>, String> {
  McpWorkspaceUsageFamily._()
    : super(
        retry: null,
        name: r'mcpWorkspaceUsageProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #1630 — the workspace's assistant usage over 30 days, counts only.
  /// An answer for another workspace is refused, not shown.

  McpWorkspaceUsageProvider call(String workspaceId) =>
      McpWorkspaceUsageProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'mcpWorkspaceUsageProvider';
}

/// #1630 — this person's own assistant usage today.

@ProviderFor(myMcpUsage)
final myMcpUsageProvider = MyMcpUsageProvider._();

/// #1630 — this person's own assistant usage today.

final class MyMcpUsageProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<McpClientUsage>>,
          List<McpClientUsage>,
          FutureOr<List<McpClientUsage>>
        >
    with
        $FutureModifier<List<McpClientUsage>>,
        $FutureProvider<List<McpClientUsage>> {
  /// #1630 — this person's own assistant usage today.
  MyMcpUsageProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'myMcpUsageProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$myMcpUsageHash();

  @$internal
  @override
  $FutureProviderElement<List<McpClientUsage>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<McpClientUsage>> create(Ref ref) {
    return myMcpUsage(ref);
  }
}

String _$myMcpUsageHash() => r'34626a01dcf0c0e9974f5c5498f520b71fe55f12';

@ProviderFor(mcpPolicyEditor)
final mcpPolicyEditorProvider = McpPolicyEditorProvider._();

final class McpPolicyEditorProvider
    extends
        $FunctionalProvider<McpPolicyEditor, McpPolicyEditor, McpPolicyEditor>
    with $Provider<McpPolicyEditor> {
  McpPolicyEditorProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mcpPolicyEditorProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mcpPolicyEditorHash();

  @$internal
  @override
  $ProviderElement<McpPolicyEditor> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  McpPolicyEditor create(Ref ref) {
    return mcpPolicyEditor(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(McpPolicyEditor value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<McpPolicyEditor>(value),
    );
  }
}

String _$mcpPolicyEditorHash() => r'5cf5176e3714d6df21cad8481a9dd1d5ef04dcde';

/// The pending eligibility requests on this database (administrators only).
/// #1625 — the installation's queue, whatever workspace is selected.

@ProviderFor(eligibilityRequests)
final eligibilityRequestsProvider = EligibilityRequestsProvider._();

/// The pending eligibility requests on this database (administrators only).
/// #1625 — the installation's queue, whatever workspace is selected.

final class EligibilityRequestsProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<EligibilityRequest>>,
          List<EligibilityRequest>,
          FutureOr<List<EligibilityRequest>>
        >
    with
        $FutureModifier<List<EligibilityRequest>>,
        $FutureProvider<List<EligibilityRequest>> {
  /// The pending eligibility requests on this database (administrators only).
  /// #1625 — the installation's queue, whatever workspace is selected.
  EligibilityRequestsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eligibilityRequestsProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eligibilityRequestsHash();

  @$internal
  @override
  $FutureProviderElement<List<EligibilityRequest>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<EligibilityRequest>> create(Ref ref) {
    return eligibilityRequests(ref);
  }
}

String _$eligibilityRequestsHash() =>
    r'c2f005b9e3252ade237480a4a10f00242c7cafd0';

/// #1809 — the installation maximum of optional fields (administrators,
/// aal2).

@ProviderFor(mcpDisclosureMaximum)
final mcpDisclosureMaximumProvider = McpDisclosureMaximumProvider._();

/// #1809 — the installation maximum of optional fields (administrators,
/// aal2).

final class McpDisclosureMaximumProvider
    extends
        $FunctionalProvider<
          AsyncValue<McpDisclosureMaximum>,
          McpDisclosureMaximum,
          FutureOr<McpDisclosureMaximum>
        >
    with
        $FutureModifier<McpDisclosureMaximum>,
        $FutureProvider<McpDisclosureMaximum> {
  /// #1809 — the installation maximum of optional fields (administrators,
  /// aal2).
  McpDisclosureMaximumProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'mcpDisclosureMaximumProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$mcpDisclosureMaximumHash();

  @$internal
  @override
  $FutureProviderElement<McpDisclosureMaximum> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<McpDisclosureMaximum> create(Ref ref) {
    return mcpDisclosureMaximum(ref);
  }
}

String _$mcpDisclosureMaximumHash() =>
    r'976fe5d46fc01a79cc86b14a8b8ceba3b3da0497';

@ProviderFor(eligibilityReview)
final eligibilityReviewProvider = EligibilityReviewProvider._();

final class EligibilityReviewProvider
    extends
        $FunctionalProvider<
          EligibilityReview,
          EligibilityReview,
          EligibilityReview
        >
    with $Provider<EligibilityReview> {
  EligibilityReviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eligibilityReviewProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eligibilityReviewHash();

  @$internal
  @override
  $ProviderElement<EligibilityReview> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  EligibilityReview create(Ref ref) {
    return eligibilityReview(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(EligibilityReview value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<EligibilityReview>(value),
    );
  }
}

String _$eligibilityReviewHash() => r'179805c70dc434014fd67287402387fc46fa0277';

/// The review of [eligibilityReviewProvider] once the server it speaks for is verified, for a page that nothing else asked
/// about it. One that could not be verified is asked again at the next read.

@ProviderFor(verifiedEligibilityReview)
final verifiedEligibilityReviewProvider = VerifiedEligibilityReviewProvider._();

/// The review of [eligibilityReviewProvider] once the server it speaks for is verified, for a page that nothing else asked
/// about it. One that could not be verified is asked again at the next read.

final class VerifiedEligibilityReviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<EligibilityReview>,
          EligibilityReview,
          FutureOr<EligibilityReview>
        >
    with
        $FutureModifier<EligibilityReview>,
        $FutureProvider<EligibilityReview> {
  /// The review of [eligibilityReviewProvider] once the server it speaks for is verified, for a page that nothing else asked
  /// about it. One that could not be verified is asked again at the next read.
  VerifiedEligibilityReviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'verifiedEligibilityReviewProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$verifiedEligibilityReviewHash();

  @$internal
  @override
  $FutureProviderElement<EligibilityReview> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<EligibilityReview> create(Ref ref) {
    return verifiedEligibilityReview(ref);
  }
}

String _$verifiedEligibilityReviewHash() =>
    r'b509cecc24a98f7d93555c53da960280c677c581';

@ProviderFor(assistantAccess)
final assistantAccessProvider = AssistantAccessProvider._();

final class AssistantAccessProvider
    extends
        $FunctionalProvider<AssistantAccess, AssistantAccess, AssistantAccess>
    with $Provider<AssistantAccess> {
  AssistantAccessProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'assistantAccessProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$assistantAccessHash();

  @$internal
  @override
  $ProviderElement<AssistantAccess> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AssistantAccess create(Ref ref) {
    return assistantAccess(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AssistantAccess value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AssistantAccess>(value),
    );
  }
}

String _$assistantAccessHash() => r'9d7298dfc931ef4c5e01d32b4ab81b630ffd7b6e';
