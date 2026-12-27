// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'instance_bundle_asset.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// How the wizard gets its bundle — the asset, or a small one in tests.

@ProviderFor(instanceBundleLoader)
final instanceBundleLoaderProvider = InstanceBundleLoaderProvider._();

/// How the wizard gets its bundle — the asset, or a small one in tests.

final class InstanceBundleLoaderProvider
    extends
        $FunctionalProvider<
          Future<InstanceBundle> Function(),
          Future<InstanceBundle> Function(),
          Future<InstanceBundle> Function()
        >
    with $Provider<Future<InstanceBundle> Function()> {
  /// How the wizard gets its bundle — the asset, or a small one in tests.
  InstanceBundleLoaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'instanceBundleLoaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$instanceBundleLoaderHash();

  @$internal
  @override
  $ProviderElement<Future<InstanceBundle> Function()> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  Future<InstanceBundle> Function() create(Ref ref) {
    return instanceBundleLoader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(Future<InstanceBundle> Function() value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<Future<InstanceBundle> Function()>(
        value,
      ),
    );
  }
}

String _$instanceBundleLoaderHash() =>
    r'0ee69dbe40bd552e88c25132b159caf53c68026e';

/// How the wizard talks to Supabase for a given access token — the real
/// API, or a fake in tests. The token lives in the wizard's state only.

@ProviderFor(supabaseManagementFactory)
final supabaseManagementFactoryProvider = SupabaseManagementFactoryProvider._();

/// How the wizard talks to Supabase for a given access token — the real
/// API, or a fake in tests. The token lives in the wizard's state only.

final class SupabaseManagementFactoryProvider
    extends
        $FunctionalProvider<
          SupabaseManagement Function(String accessToken),
          SupabaseManagement Function(String accessToken),
          SupabaseManagement Function(String accessToken)
        >
    with $Provider<SupabaseManagement Function(String accessToken)> {
  /// How the wizard talks to Supabase for a given access token — the real
  /// API, or a fake in tests. The token lives in the wizard's state only.
  SupabaseManagementFactoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'supabaseManagementFactoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$supabaseManagementFactoryHash();

  @$internal
  @override
  $ProviderElement<SupabaseManagement Function(String accessToken)>
  $createElement($ProviderPointer pointer) => $ProviderElement(pointer);

  @override
  SupabaseManagement Function(String accessToken) create(Ref ref) {
    return supabaseManagementFactory(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(
    SupabaseManagement Function(String accessToken) value,
  ) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<SupabaseManagement Function(String accessToken)>(
            value,
          ),
    );
  }
}

String _$supabaseManagementFactoryHash() =>
    r'bcbd0aae5e27d8adacee756e6fe3d06cb5db50ca';

/// #1308 S3 — the in-app doctor: the same `InstanceDoctor.examine` the CLI
/// runs, judged against the bundle and the lists of policies and rights this app carries.
/// One runner for the wizard's finish and the Server screen's full check
/// (#1309); tests replace it with canned findings.

@ProviderFor(instanceDoctorRunner)
final instanceDoctorRunnerProvider = InstanceDoctorRunnerProvider._();

/// #1308 S3 — the in-app doctor: the same `InstanceDoctor.examine` the CLI
/// runs, judged against the bundle and the lists of policies and rights this app carries.
/// One runner for the wizard's finish and the Server screen's full check
/// (#1309); tests replace it with canned findings.

final class InstanceDoctorRunnerProvider
    extends
        $FunctionalProvider<
          Future<List<DoctorFinding>> Function(
            SupabaseManagement api,
            String projectRef,
          ),
          Future<List<DoctorFinding>> Function(
            SupabaseManagement api,
            String projectRef,
          ),
          Future<List<DoctorFinding>> Function(
            SupabaseManagement api,
            String projectRef,
          )
        >
    with
        $Provider<
          Future<List<DoctorFinding>> Function(
            SupabaseManagement api,
            String projectRef,
          )
        > {
  /// #1308 S3 — the in-app doctor: the same `InstanceDoctor.examine` the CLI
  /// runs, judged against the bundle and the lists of policies and rights this app carries.
  /// One runner for the wizard's finish and the Server screen's full check
  /// (#1309); tests replace it with canned findings.
  InstanceDoctorRunnerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'instanceDoctorRunnerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$instanceDoctorRunnerHash();

  @$internal
  @override
  $ProviderElement<
    Future<List<DoctorFinding>> Function(
      SupabaseManagement api,
      String projectRef,
    )
  >
  $createElement($ProviderPointer pointer) => $ProviderElement(pointer);

  @override
  Future<List<DoctorFinding>> Function(
    SupabaseManagement api,
    String projectRef,
  )
  create(Ref ref) {
    return instanceDoctorRunner(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(
    Future<List<DoctorFinding>> Function(
      SupabaseManagement api,
      String projectRef,
    )
    value,
  ) {
    return $ProviderOverride(
      origin: this,
      providerOverride:
          $SyncValueProvider<
            Future<List<DoctorFinding>> Function(
              SupabaseManagement api,
              String projectRef,
            )
          >(value),
    );
  }
}

String _$instanceDoctorRunnerHash() =>
    r'efa01256c9cb7fe48074a3de539104e8062a233c';
