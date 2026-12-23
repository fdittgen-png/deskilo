// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'attention_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(updateSeenStore)
final updateSeenStoreProvider = UpdateSeenStoreFamily._();

final class UpdateSeenStoreProvider
    extends
        $FunctionalProvider<UpdateSeenStore, UpdateSeenStore, UpdateSeenStore>
    with $Provider<UpdateSeenStore> {
  UpdateSeenStoreProvider._({
    required UpdateSeenStoreFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'updateSeenStoreProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$updateSeenStoreHash();

  @override
  String toString() {
    return r'updateSeenStoreProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $ProviderElement<UpdateSeenStore> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  UpdateSeenStore create(Ref ref) {
    final argument = this.argument as String;
    return updateSeenStore(ref, argument);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(UpdateSeenStore value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<UpdateSeenStore>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is UpdateSeenStoreProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$updateSeenStoreHash() => r'a051ece75fba0d33140fb8e91c510a13052e11e9';

final class UpdateSeenStoreFamily extends $Family
    with $FunctionalFamilyOverride<UpdateSeenStore, String> {
  UpdateSeenStoreFamily._()
    : super(
        retry: null,
        name: r'updateSeenStoreProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  UpdateSeenStoreProvider call(String key) =>
      UpdateSeenStoreProvider._(argument: key, from: this);

  @override
  String toString() => r'updateSeenStoreProvider';
}

/// A device acknowledgement belongs to one person, server and workspace.

@ProviderFor(attentionScope)
final attentionScopeProvider = AttentionScopeProvider._();

/// A device acknowledgement belongs to one person, server and workspace.

final class AttentionScopeProvider
    extends $FunctionalProvider<String?, String?, String?>
    with $Provider<String?> {
  /// A device acknowledgement belongs to one person, server and workspace.
  AttentionScopeProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attentionScopeProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attentionScopeHash();

  @$internal
  @override
  $ProviderElement<String?> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  String? create(Ref ref) {
    return attentionScope(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(String? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<String?>(value),
    );
  }
}

String _$attentionScopeHash() => r'70cbfc0427df97e08d205537c9fe6ea0b7b4ae50';

/// Badges clear immediately; the currently visible feed retains its new rows.

@ProviderFor(UpdatesSeen)
final updatesSeenProvider = UpdatesSeenFamily._();

/// Badges clear immediately; the currently visible feed retains its new rows.
final class UpdatesSeenProvider
    extends $AsyncNotifierProvider<UpdatesSeen, UpdateReadState> {
  /// Badges clear immediately; the currently visible feed retains its new rows.
  UpdatesSeenProvider._({
    required UpdatesSeenFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'updatesSeenProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$updatesSeenHash();

  @override
  String toString() {
    return r'updatesSeenProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  UpdatesSeen create() => UpdatesSeen();

  @override
  bool operator ==(Object other) {
    return other is UpdatesSeenProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$updatesSeenHash() => r'cbfeb72b576f8a53c33f1df7795381921e2d30b7';

/// Badges clear immediately; the currently visible feed retains its new rows.

final class UpdatesSeenFamily extends $Family
    with
        $ClassFamilyOverride<
          UpdatesSeen,
          AsyncValue<UpdateReadState>,
          UpdateReadState,
          FutureOr<UpdateReadState>,
          String
        > {
  UpdatesSeenFamily._()
    : super(
        retry: null,
        name: r'updatesSeenProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// Badges clear immediately; the currently visible feed retains its new rows.

  UpdatesSeenProvider call(String scope) =>
      UpdatesSeenProvider._(argument: scope, from: this);

  @override
  String toString() => r'updatesSeenProvider';
}

/// Badges clear immediately; the currently visible feed retains its new rows.

abstract class _$UpdatesSeen extends $AsyncNotifier<UpdateReadState> {
  late final _$args = ref.$arg as String;
  String get scope => _$args;

  FutureOr<UpdateReadState> build(String scope);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<UpdateReadState>, UpdateReadState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<UpdateReadState>, UpdateReadState>,
              AsyncValue<UpdateReadState>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}

/// #5193 — the one computation of what waits for me in the active space.
/// The inbox, the app icon and the active space's tile all read it.
/// It uses the same authorized feed and pending-decision list as Alerts.
/// An unread pending event counts once, and direct messages stay in Messages.

@ProviderFor(attentionReading)
final attentionReadingProvider = AttentionReadingProvider._();

/// #5193 — the one computation of what waits for me in the active space.
/// The inbox, the app icon and the active space's tile all read it.
/// It uses the same authorized feed and pending-decision list as Alerts.
/// An unread pending event counts once, and direct messages stay in Messages.

final class AttentionReadingProvider
    extends
        $FunctionalProvider<
          AttentionReading,
          AttentionReading,
          AttentionReading
        >
    with $Provider<AttentionReading> {
  /// #5193 — the one computation of what waits for me in the active space.
  /// The inbox, the app icon and the active space's tile all read it.
  /// It uses the same authorized feed and pending-decision list as Alerts.
  /// An unread pending event counts once, and direct messages stay in Messages.
  AttentionReadingProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'attentionReadingProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$attentionReadingHash();

  @$internal
  @override
  $ProviderElement<AttentionReading> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AttentionReading create(Ref ref) {
    return attentionReading(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttentionReading value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttentionReading>(value),
    );
  }
}

String _$attentionReadingHash() => r'e2f976d4dd580c46d3ba478c19a036ad2f66e64e';

/// What the inbox shows: a source that is loading or failed counts as empty.

@ProviderFor(workspaceAttention)
final workspaceAttentionProvider = WorkspaceAttentionProvider._();

/// What the inbox shows: a source that is loading or failed counts as empty.

final class WorkspaceAttentionProvider
    extends
        $FunctionalProvider<AttentionCounts, AttentionCounts, AttentionCounts>
    with $Provider<AttentionCounts> {
  /// What the inbox shows: a source that is loading or failed counts as empty.
  WorkspaceAttentionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'workspaceAttentionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$workspaceAttentionHash();

  @$internal
  @override
  $ProviderElement<AttentionCounts> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AttentionCounts create(Ref ref) {
    return workspaceAttention(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttentionCounts value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttentionCounts>(value),
    );
  }
}

String _$workspaceAttentionHash() =>
    r'a9f5d8aa3d485e41e0a384de334d97632a49c95c';

/// Whether the Alerts are on the screen now. The page says so itself.

@ProviderFor(AlertsOnScreen)
final alertsOnScreenProvider = AlertsOnScreenProvider._();

/// Whether the Alerts are on the screen now. The page says so itself.
final class AlertsOnScreenProvider
    extends $NotifierProvider<AlertsOnScreen, bool> {
  /// Whether the Alerts are on the screen now. The page says so itself.
  AlertsOnScreenProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'alertsOnScreenProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$alertsOnScreenHash();

  @$internal
  @override
  AlertsOnScreen create() => AlertsOnScreen();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$alertsOnScreenHash() => r'2c6594477e12d9c598bf374a5f50157d789dc709';

/// Whether the Alerts are on the screen now. The page says so itself.

abstract class _$AlertsOnScreen extends $Notifier<bool> {
  bool build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<bool, bool>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<bool, bool>,
              bool,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}

/// The counts the shell and the Alerts page both write down. Opening the page marks its rows as read at once, for the app
/// icon and the next visit; while the page stands there its rows still read as new, so the shell counts them too.

@ProviderFor(shownAttention)
final shownAttentionProvider = ShownAttentionProvider._();

/// The counts the shell and the Alerts page both write down. Opening the page marks its rows as read at once, for the app
/// icon and the next visit; while the page stands there its rows still read as new, so the shell counts them too.

final class ShownAttentionProvider
    extends
        $FunctionalProvider<AttentionCounts, AttentionCounts, AttentionCounts>
    with $Provider<AttentionCounts> {
  /// The counts the shell and the Alerts page both write down. Opening the page marks its rows as read at once, for the app
  /// icon and the next visit; while the page stands there its rows still read as new, so the shell counts them too.
  ShownAttentionProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'shownAttentionProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$shownAttentionHash();

  @$internal
  @override
  $ProviderElement<AttentionCounts> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AttentionCounts create(Ref ref) {
    return shownAttention(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AttentionCounts value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AttentionCounts>(value),
    );
  }
}

String _$shownAttentionHash() => r'4bc8cdd88d905f7436a979707a4c7e14832b92a4';

/// #5193 — the app icon's number: the inbox's total, but only once every
/// source it reads was read. A loading source is [AsyncLoading], a failed
/// one [AsyncError]: neither is a number to write on the icon.

@ProviderFor(appBadgeCount)
final appBadgeCountProvider = AppBadgeCountProvider._();

/// #5193 — the app icon's number: the inbox's total, but only once every
/// source it reads was read. A loading source is [AsyncLoading], a failed
/// one [AsyncError]: neither is a number to write on the icon.

final class AppBadgeCountProvider
    extends
        $FunctionalProvider<AsyncValue<int>, AsyncValue<int>, AsyncValue<int>>
    with $Provider<AsyncValue<int>> {
  /// #5193 — the app icon's number: the inbox's total, but only once every
  /// source it reads was read. A loading source is [AsyncLoading], a failed
  /// one [AsyncError]: neither is a number to write on the icon.
  AppBadgeCountProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appBadgeCountProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appBadgeCountHash();

  @$internal
  @override
  $ProviderElement<AsyncValue<int>> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  AsyncValue<int> create(Ref ref) {
    return appBadgeCount(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(AsyncValue<int> value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<AsyncValue<int>>(value),
    );
  }
}

String _$appBadgeCountHash() => r'8f8c8717d5bdd096e885bcb6445ac6ad4a284660';

/// #5193 — the one writer of the app icon's number. A count that cannot be
/// read leaves the icon as it was and is traced; it is never written as 0.

@ProviderFor(appBadgeSync)
final appBadgeSyncProvider = AppBadgeSyncProvider._();

/// #5193 — the one writer of the app icon's number. A count that cannot be
/// read leaves the icon as it was and is traced; it is never written as 0.

final class AppBadgeSyncProvider extends $FunctionalProvider<void, void, void>
    with $Provider<void> {
  /// #5193 — the one writer of the app icon's number. A count that cannot be
  /// read leaves the icon as it was and is traced; it is never written as 0.
  AppBadgeSyncProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'appBadgeSyncProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$appBadgeSyncHash();

  @$internal
  @override
  $ProviderElement<void> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  void create(Ref ref) {
    return appBadgeSync(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(void value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<void>(value),
    );
  }
}

String _$appBadgeSyncHash() => r'65e63b229e5f0a3209acf31188d63d7204a8d3fd';
