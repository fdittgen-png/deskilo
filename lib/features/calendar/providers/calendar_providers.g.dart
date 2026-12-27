// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(calendarRepository)
final calendarRepositoryProvider = CalendarRepositoryProvider._();

final class CalendarRepositoryProvider
    extends
        $FunctionalProvider<
          CalendarRepository,
          CalendarRepository,
          CalendarRepository
        >
    with $Provider<CalendarRepository> {
  CalendarRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'calendarRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$calendarRepositoryHash();

  @$internal
  @override
  $ProviderElement<CalendarRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  CalendarRepository create(Ref ref) {
    return calendarRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CalendarRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CalendarRepository>(value),
    );
  }
}

String _$calendarRepositoryHash() =>
    r'46e55f29890919f5d3bd8bd5a04b11ef55c8d351';

/// One range of the hub (#718), cached per [query] — a re-tap of the
/// same day costs nothing, a different day is a different key. Realtime
/// invalidates the whole family when any dated table changes, so a
/// booking made on another device lands in the open range too.

@ProviderFor(calendarItems)
final calendarItemsProvider = CalendarItemsFamily._();

/// One range of the hub (#718), cached per [query] — a re-tap of the
/// same day costs nothing, a different day is a different key. Realtime
/// invalidates the whole family when any dated table changes, so a
/// booking made on another device lands in the open range too.

final class CalendarItemsProvider
    extends
        $FunctionalProvider<
          AsyncValue<CalendarPage>,
          CalendarPage,
          FutureOr<CalendarPage>
        >
    with $FutureModifier<CalendarPage>, $FutureProvider<CalendarPage> {
  /// One range of the hub (#718), cached per [query] — a re-tap of the
  /// same day costs nothing, a different day is a different key. Realtime
  /// invalidates the whole family when any dated table changes, so a
  /// booking made on another device lands in the open range too.
  CalendarItemsProvider._({
    required CalendarItemsFamily super.from,
    required CalendarQuery super.argument,
  }) : super(
         retry: null,
         name: r'calendarItemsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$calendarItemsHash();

  @override
  String toString() {
    return r'calendarItemsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<CalendarPage> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CalendarPage> create(Ref ref) {
    final argument = this.argument as CalendarQuery;
    return calendarItems(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is CalendarItemsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$calendarItemsHash() => r'fff304496d28d863670c851106c7a20d384cff8a';

/// One range of the hub (#718), cached per [query] — a re-tap of the
/// same day costs nothing, a different day is a different key. Realtime
/// invalidates the whole family when any dated table changes, so a
/// booking made on another device lands in the open range too.

final class CalendarItemsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<CalendarPage>, CalendarQuery> {
  CalendarItemsFamily._()
    : super(
        retry: null,
        name: r'calendarItemsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One range of the hub (#718), cached per [query] — a re-tap of the
  /// same day costs nothing, a different day is a different key. Realtime
  /// invalidates the whole family when any dated table changes, so a
  /// booking made on another device lands in the open range too.

  CalendarItemsProvider call(CalendarQuery query) =>
      CalendarItemsProvider._(argument: query, from: this);

  @override
  String toString() => r'calendarItemsProvider';
}

/// Who could look at my data (#719) in [business], asked where it lives; in the open one without an id.

@ProviderFor(whoCanAccessMe)
final whoCanAccessMeProvider = WhoCanAccessMeFamily._();

/// Who could look at my data (#719) in [business], asked where it lives; in the open one without an id.

final class WhoCanAccessMeProvider
    extends
        $FunctionalProvider<
          AsyncValue<AccessMap>,
          AccessMap,
          FutureOr<AccessMap>
        >
    with $FutureModifier<AccessMap>, $FutureProvider<AccessMap> {
  /// Who could look at my data (#719) in [business], asked where it lives; in the open one without an id.
  WhoCanAccessMeProvider._({
    required WhoCanAccessMeFamily super.from,
    required String? super.argument,
  }) : super(
         retry: null,
         name: r'whoCanAccessMeProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$whoCanAccessMeHash();

  @override
  String toString() {
    return r'whoCanAccessMeProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<AccessMap> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<AccessMap> create(Ref ref) {
    final argument = this.argument as String?;
    return whoCanAccessMe(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WhoCanAccessMeProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$whoCanAccessMeHash() => r'e311f36f591dc280fe359830295847865aac5b02';

/// Who could look at my data (#719) in [business], asked where it lives; in the open one without an id.

final class WhoCanAccessMeFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<AccessMap>, String?> {
  WhoCanAccessMeFamily._()
    : super(
        retry: null,
        name: r'whoCanAccessMeProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Who could look at my data (#719) in [business], asked where it lives; in the open one without an id.

  WhoCanAccessMeProvider call([String? business]) =>
      WhoCanAccessMeProvider._(argument: business, from: this);

  @override
  String toString() => r'whoCanAccessMeProvider';
}

/// Who DID look (#719) in [business], or in the open one without an id: rows about me, or the workspace's for a member
/// who manages members — the server decides which.

@ProviderFor(dataAccessLog)
final dataAccessLogProvider = DataAccessLogFamily._();

/// Who DID look (#719) in [business], or in the open one without an id: rows about me, or the workspace's for a member
/// who manages members — the server decides which.

final class DataAccessLogProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<DataAccessEntry>>,
          List<DataAccessEntry>,
          FutureOr<List<DataAccessEntry>>
        >
    with
        $FutureModifier<List<DataAccessEntry>>,
        $FutureProvider<List<DataAccessEntry>> {
  /// Who DID look (#719) in [business], or in the open one without an id: rows about me, or the workspace's for a member
  /// who manages members — the server decides which.
  DataAccessLogProvider._({
    required DataAccessLogFamily super.from,
    required String? super.argument,
  }) : super(
         retry: null,
         name: r'dataAccessLogProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$dataAccessLogHash();

  @override
  String toString() {
    return r'dataAccessLogProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<List<DataAccessEntry>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<DataAccessEntry>> create(Ref ref) {
    final argument = this.argument as String?;
    return dataAccessLog(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is DataAccessLogProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$dataAccessLogHash() => r'cfcb840f27538dfce89ab14132e3b9f4d7228428';

/// Who DID look (#719) in [business], or in the open one without an id: rows about me, or the workspace's for a member
/// who manages members — the server decides which.

final class DataAccessLogFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<List<DataAccessEntry>>, String?> {
  DataAccessLogFamily._()
    : super(
        retry: null,
        name: r'dataAccessLogProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Who DID look (#719) in [business], or in the open one without an id: rows about me, or the workspace's for a member
  /// who manages members — the server decides which.

  DataAccessLogProvider call([String? business]) =>
      DataAccessLogProvider._(argument: business, from: this);

  @override
  String toString() => r'dataAccessLogProvider';
}
