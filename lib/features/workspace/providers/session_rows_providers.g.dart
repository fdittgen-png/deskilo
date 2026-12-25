// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'session_rows_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Where the rows come from: the server that answers the figures. The Demo puts its own here; any other source of figures
/// has no rows, and every question says so.

@ProviderFor(sessionRowsRepository)
final sessionRowsRepositoryProvider = SessionRowsRepositoryProvider._();

/// Where the rows come from: the server that answers the figures. The Demo puts its own here; any other source of figures
/// has no rows, and every question says so.

final class SessionRowsRepositoryProvider
    extends
        $FunctionalProvider<
          SessionRowsRepository,
          SessionRowsRepository,
          SessionRowsRepository
        >
    with $Provider<SessionRowsRepository> {
  /// Where the rows come from: the server that answers the figures. The Demo puts its own here; any other source of figures
  /// has no rows, and every question says so.
  SessionRowsRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionRowsRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionRowsRepositoryHash();

  @$internal
  @override
  $ProviderElement<SessionRowsRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionRowsRepository create(Ref ref) {
    return sessionRowsRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionRowsRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionRowsRepository>(value),
    );
  }
}

String _$sessionRowsRepositoryHash() =>
    r'71681db77447c20f0569405cfa2f34eda1442e8f';

/// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.

@ProviderFor(SessionRows)
final sessionRowsProvider = SessionRowsFamily._();

/// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.
final class SessionRowsProvider
    extends $AsyncNotifierProvider<SessionRows, SessionRowsRead> {
  /// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.
  SessionRowsProvider._({
    required SessionRowsFamily super.from,
    required SessionRowsQuestion super.argument,
  }) : super(
         retry: biRetry,
         name: r'sessionRowsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$sessionRowsHash();

  @override
  String toString() {
    return r'sessionRowsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  SessionRows create() => SessionRows();

  @override
  bool operator ==(Object other) {
    return other is SessionRowsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$sessionRowsHash() => r'a8a3a1ea797e57756c34ae5fb58c1cda872b5294';

/// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.

final class SessionRowsFamily extends $Family
    with
        $ClassFamilyOverride<
          SessionRows,
          AsyncValue<SessionRowsRead>,
          SessionRowsRead,
          FutureOr<SessionRowsRead>,
          SessionRowsQuestion
        > {
  SessionRowsFamily._()
    : super(
        retry: biRetry,
        name: r'sessionRowsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.

  SessionRowsProvider call(SessionRowsQuestion question) =>
      SessionRowsProvider._(argument: question, from: this);

  @override
  String toString() => r'sessionRowsProvider';
}

/// Reads the rows of one question. Rows of another currency than the question's are of another figure and left out.

abstract class _$SessionRows extends $AsyncNotifier<SessionRowsRead> {
  late final _$args = ref.$arg as SessionRowsQuestion;
  SessionRowsQuestion get question => _$args;

  FutureOr<SessionRowsRead> build(SessionRowsQuestion question);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<AsyncValue<SessionRowsRead>, SessionRowsRead>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<AsyncValue<SessionRowsRead>, SessionRowsRead>,
              AsyncValue<SessionRowsRead>,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args));
  }
}
