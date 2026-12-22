// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'active_workspace_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The business this session is in. At START-UP the person's DEFAULT profile
/// wins (#322; server-first since #458, so a fresh install lands on it), else
/// the device's memory, kept per account (#1823). From then on the business
/// stays until the person changes it, signs out or loses it: a saved default
/// that changes meanwhile counts at the next start only. Null: no space
/// chosen yet.

@ProviderFor(ActiveWorkspaceId)
final activeWorkspaceIdProvider = ActiveWorkspaceIdProvider._();

/// The business this session is in. At START-UP the person's DEFAULT profile
/// wins (#322; server-first since #458, so a fresh install lands on it), else
/// the device's memory, kept per account (#1823). From then on the business
/// stays until the person changes it, signs out or loses it: a saved default
/// that changes meanwhile counts at the next start only. Null: no space
/// chosen yet.
final class ActiveWorkspaceIdProvider
    extends $AsyncNotifierProvider<ActiveWorkspaceId, String?> {
  /// The business this session is in. At START-UP the person's DEFAULT profile
  /// wins (#322; server-first since #458, so a fresh install lands on it), else
  /// the device's memory, kept per account (#1823). From then on the business
  /// stays until the person changes it, signs out or loses it: a saved default
  /// that changes meanwhile counts at the next start only. Null: no space
  /// chosen yet.
  ActiveWorkspaceIdProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'activeWorkspaceIdProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$activeWorkspaceIdHash();

  @$internal
  @override
  ActiveWorkspaceId create() => ActiveWorkspaceId();
}

String _$activeWorkspaceIdHash() => r'31399a3c17739bef7bf8a15b53f12eea8fc62bea';

/// The business this session is in. At START-UP the person's DEFAULT profile
/// wins (#322; server-first since #458, so a fresh install lands on it), else
/// the device's memory, kept per account (#1823). From then on the business
/// stays until the person changes it, signs out or loses it: a saved default
/// that changes meanwhile counts at the next start only. Null: no space
/// chosen yet.

abstract class _$ActiveWorkspaceId extends $AsyncNotifier<String?> {
  FutureOr<String?> build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<String?>, String?>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<String?>, String?>,
              AsyncValue<String?>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
