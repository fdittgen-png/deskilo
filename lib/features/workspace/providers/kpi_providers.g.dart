// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'kpi_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning

@ProviderFor(kpiRepository)
final kpiRepositoryProvider = KpiRepositoryProvider._();

final class KpiRepositoryProvider
    extends $FunctionalProvider<KpiRepository, KpiRepository, KpiRepository>
    with $Provider<KpiRepository> {
  KpiRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'kpiRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$kpiRepositoryHash();

  @$internal
  @override
  $ProviderElement<KpiRepository> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  KpiRepository create(Ref ref) {
    return kpiRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(KpiRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<KpiRepository>(value),
    );
  }
}

String _$kpiRepositoryHash() => r'66194a70b45dfb89eb364e6f9b12da3c3d32e149';

/// Reads the classes held where no server batch does: the Demo's reader; null everywhere else.

@ProviderFor(sessionFiguresReader)
final sessionFiguresReaderProvider = SessionFiguresReaderProvider._();

/// Reads the classes held where no server batch does: the Demo's reader; null everywhere else.

final class SessionFiguresReaderProvider
    extends
        $FunctionalProvider<
          SessionFiguresReader?,
          SessionFiguresReader?,
          SessionFiguresReader?
        >
    with $Provider<SessionFiguresReader?> {
  /// Reads the classes held where no server batch does: the Demo's reader; null everywhere else.
  SessionFiguresReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionFiguresReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionFiguresReaderHash();

  @$internal
  @override
  $ProviderElement<SessionFiguresReader?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionFiguresReader? create(Ref ref) {
    return sessionFiguresReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionFiguresReader? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionFiguresReader?>(value),
    );
  }
}

String _$sessionFiguresReaderHash() =>
    r'708f1f6d2f34bcf890f72e45f112f8759947207d';

/// Reads the three amounts of the classes where no server batch does: the Demo's reader; null everywhere else.

@ProviderFor(sessionSalesReader)
final sessionSalesReaderProvider = SessionSalesReaderProvider._();

/// Reads the three amounts of the classes where no server batch does: the Demo's reader; null everywhere else.

final class SessionSalesReaderProvider
    extends
        $FunctionalProvider<
          SessionSalesReader?,
          SessionSalesReader?,
          SessionSalesReader?
        >
    with $Provider<SessionSalesReader?> {
  /// Reads the three amounts of the classes where no server batch does: the Demo's reader; null everywhere else.
  SessionSalesReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'sessionSalesReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$sessionSalesReaderHash();

  @$internal
  @override
  $ProviderElement<SessionSalesReader?> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  SessionSalesReader? create(Ref ref) {
    return sessionSalesReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(SessionSalesReader? value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<SessionSalesReader?>(value),
    );
  }
}

String _$sessionSalesReaderHash() =>
    r'5d7f349a91345c6af08bfd324268e2dda2263af1';

/// #2578 — many figures in one read. The server's batch when the KPI
/// repository is the server's; otherwise (tests, the demonstration) each
/// figure is asked of the repository on its own.

@ProviderFor(biBatchReader)
final biBatchReaderProvider = BiBatchReaderProvider._();

/// #2578 — many figures in one read. The server's batch when the KPI
/// repository is the server's; otherwise (tests, the demonstration) each
/// figure is asked of the repository on its own.

final class BiBatchReaderProvider
    extends $FunctionalProvider<KpiBatchReader, KpiBatchReader, KpiBatchReader>
    with $Provider<KpiBatchReader> {
  /// #2578 — many figures in one read. The server's batch when the KPI
  /// repository is the server's; otherwise (tests, the demonstration) each
  /// figure is asked of the repository on its own.
  BiBatchReaderProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'biBatchReaderProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$biBatchReaderHash();

  @$internal
  @override
  $ProviderElement<KpiBatchReader> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  KpiBatchReader create(Ref ref) {
    return biBatchReader(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(KpiBatchReader value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<KpiBatchReader>(value),
    );
  }
}

String _$biBatchReaderHash() => r'45dd0586cfff684460b093e87b0794cd7ccc7458';

/// #1924 — the finance KPIs.

@ProviderFor(financeKpiRepository)
final financeKpiRepositoryProvider = FinanceKpiRepositoryProvider._();

/// #1924 — the finance KPIs.

final class FinanceKpiRepositoryProvider
    extends
        $FunctionalProvider<
          FinanceKpiRepository,
          FinanceKpiRepository,
          FinanceKpiRepository
        >
    with $Provider<FinanceKpiRepository> {
  /// #1924 — the finance KPIs.
  FinanceKpiRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'financeKpiRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$financeKpiRepositoryHash();

  @$internal
  @override
  $ProviderElement<FinanceKpiRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  FinanceKpiRepository create(Ref ref) {
    return financeKpiRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(FinanceKpiRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<FinanceKpiRepository>(value),
    );
  }
}

String _$financeKpiRepositoryHash() =>
    r'839f4050e067f67aa83db49ffc6cacc0f5996938';

/// One read per workspace and months, shared by every finance card.

@ProviderFor(financeSummary)
final financeSummaryProvider = FinanceSummaryFamily._();

/// One read per workspace and months, shared by every finance card.

final class FinanceSummaryProvider
    extends
        $FunctionalProvider<
          AsyncValue<FinanceSummaryKpi>,
          FinanceSummaryKpi,
          FutureOr<FinanceSummaryKpi>
        >
    with
        $FutureModifier<FinanceSummaryKpi>,
        $FutureProvider<FinanceSummaryKpi> {
  /// One read per workspace and months, shared by every finance card.
  FinanceSummaryProvider._({
    required FinanceSummaryFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'financeSummaryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$financeSummaryHash();

  @override
  String toString() {
    return r'financeSummaryProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<FinanceSummaryKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<FinanceSummaryKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return financeSummary(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is FinanceSummaryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$financeSummaryHash() => r'a4ba3897ff58f97e75aed309a85761fd226bae22';

/// One read per workspace and months, shared by every finance card.

final class FinanceSummaryFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<FinanceSummaryKpi>,
          (String, String, String)
        > {
  FinanceSummaryFamily._()
    : super(
        retry: kpiRetry,
        name: r'financeSummaryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One read per workspace and months, shared by every finance card.

  FinanceSummaryProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => FinanceSummaryProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'financeSummaryProvider';
}

/// #2582 — the purchase figures.

@ProviderFor(purchaseKpiRepository)
final purchaseKpiRepositoryProvider = PurchaseKpiRepositoryProvider._();

/// #2582 — the purchase figures.

final class PurchaseKpiRepositoryProvider
    extends
        $FunctionalProvider<
          PurchaseKpiRepository,
          PurchaseKpiRepository,
          PurchaseKpiRepository
        >
    with $Provider<PurchaseKpiRepository> {
  /// #2582 — the purchase figures.
  PurchaseKpiRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'purchaseKpiRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$purchaseKpiRepositoryHash();

  @$internal
  @override
  $ProviderElement<PurchaseKpiRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  PurchaseKpiRepository create(Ref ref) {
    return purchaseKpiRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(PurchaseKpiRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<PurchaseKpiRepository>(value),
    );
  }
}

String _$purchaseKpiRepositoryHash() =>
    r'3e67a26c4af123239e3e20b1742f87156fbadf66';

/// One read per workspace and months, shared by every purchase card.

@ProviderFor(purchaseSummary)
final purchaseSummaryProvider = PurchaseSummaryFamily._();

/// One read per workspace and months, shared by every purchase card.

final class PurchaseSummaryProvider
    extends
        $FunctionalProvider<
          AsyncValue<PurchaseSummaryKpi>,
          PurchaseSummaryKpi,
          FutureOr<PurchaseSummaryKpi>
        >
    with
        $FutureModifier<PurchaseSummaryKpi>,
        $FutureProvider<PurchaseSummaryKpi> {
  /// One read per workspace and months, shared by every purchase card.
  PurchaseSummaryProvider._({
    required PurchaseSummaryFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'purchaseSummaryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$purchaseSummaryHash();

  @override
  String toString() {
    return r'purchaseSummaryProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PurchaseSummaryKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PurchaseSummaryKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return purchaseSummary(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is PurchaseSummaryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$purchaseSummaryHash() => r'6389143842519190af6157420e07bd726676e09a';

/// One read per workspace and months, shared by every purchase card.

final class PurchaseSummaryFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<PurchaseSummaryKpi>,
          (String, String, String)
        > {
  PurchaseSummaryFamily._()
    : super(
        retry: kpiRetry,
        name: r'purchaseSummaryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One read per workspace and months, shared by every purchase card.

  PurchaseSummaryProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => PurchaseSummaryProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'purchaseSummaryProvider';
}

/// #5206 — the bank figures.

@ProviderFor(bankKpiRepository)
final bankKpiRepositoryProvider = BankKpiRepositoryProvider._();

/// #5206 — the bank figures.

final class BankKpiRepositoryProvider
    extends
        $FunctionalProvider<
          BankKpiRepository,
          BankKpiRepository,
          BankKpiRepository
        >
    with $Provider<BankKpiRepository> {
  /// #5206 — the bank figures.
  BankKpiRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'bankKpiRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$bankKpiRepositoryHash();

  @$internal
  @override
  $ProviderElement<BankKpiRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  BankKpiRepository create(Ref ref) {
    return bankKpiRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(BankKpiRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<BankKpiRepository>(value),
    );
  }
}

String _$bankKpiRepositoryHash() => r'ee65e02ebc29a6792263953d3b3cd6347ef0fdd8';

/// One read per workspace and months, shared by every bank card.

@ProviderFor(bankMovements)
final bankMovementsProvider = BankMovementsFamily._();

/// One read per workspace and months, shared by every bank card.

final class BankMovementsProvider
    extends
        $FunctionalProvider<
          AsyncValue<BankMovementsKpi>,
          BankMovementsKpi,
          FutureOr<BankMovementsKpi>
        >
    with $FutureModifier<BankMovementsKpi>, $FutureProvider<BankMovementsKpi> {
  /// One read per workspace and months, shared by every bank card.
  BankMovementsProvider._({
    required BankMovementsFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'bankMovementsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$bankMovementsHash();

  @override
  String toString() {
    return r'bankMovementsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<BankMovementsKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BankMovementsKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return bankMovements(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is BankMovementsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$bankMovementsHash() => r'0357c55ed2cebde8bb81f4e6827b1d66e19e75d4';

/// One read per workspace and months, shared by every bank card.

final class BankMovementsFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<BankMovementsKpi>,
          (String, String, String)
        > {
  BankMovementsFamily._()
    : super(
        retry: kpiRetry,
        name: r'bankMovementsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One read per workspace and months, shared by every bank card.

  BankMovementsProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => BankMovementsProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'bankMovementsProvider';
}

/// #2582 C2 — the cost figures.

@ProviderFor(costKpiRepository)
final costKpiRepositoryProvider = CostKpiRepositoryProvider._();

/// #2582 C2 — the cost figures.

final class CostKpiRepositoryProvider
    extends
        $FunctionalProvider<
          CostKpiRepository,
          CostKpiRepository,
          CostKpiRepository
        >
    with $Provider<CostKpiRepository> {
  /// #2582 C2 — the cost figures.
  CostKpiRepositoryProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'costKpiRepositoryProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$costKpiRepositoryHash();

  @$internal
  @override
  $ProviderElement<CostKpiRepository> $createElement(
    $ProviderPointer pointer,
  ) => $ProviderElement(pointer);

  @override
  CostKpiRepository create(Ref ref) {
    return costKpiRepository(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(CostKpiRepository value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<CostKpiRepository>(value),
    );
  }
}

String _$costKpiRepositoryHash() => r'95ea707ebc9f5e2a165b4d1c9dbf0d0b1755de7c';

/// One read per workspace and months, shared by every cost card.

@ProviderFor(costSummary)
final costSummaryProvider = CostSummaryFamily._();

/// One read per workspace and months, shared by every cost card.

final class CostSummaryProvider
    extends
        $FunctionalProvider<
          AsyncValue<CostSummaryKpi>,
          CostSummaryKpi,
          FutureOr<CostSummaryKpi>
        >
    with $FutureModifier<CostSummaryKpi>, $FutureProvider<CostSummaryKpi> {
  /// One read per workspace and months, shared by every cost card.
  CostSummaryProvider._({
    required CostSummaryFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'costSummaryProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$costSummaryHash();

  @override
  String toString() {
    return r'costSummaryProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<CostSummaryKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<CostSummaryKpi> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return costSummary(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is CostSummaryProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$costSummaryHash() => r'dc56dbfd67bb29697937940d61402f251827f45b';

/// One read per workspace and months, shared by every cost card.

final class CostSummaryFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<CostSummaryKpi>,
          (String, String, String)
        > {
  CostSummaryFamily._()
    : super(
        retry: kpiRetry,
        name: r'costSummaryProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// One read per workspace and months, shared by every cost card.

  CostSummaryProvider call(
    String workspaceId,
    String fromMonth,
    String toMonth,
  ) => CostSummaryProvider._(
    argument: (workspaceId, fromMonth, toMonth),
    from: this,
  );

  @override
  String toString() => r'costSummaryProvider';
}

/// Seat utilisation of one calendar month, on the workspace clock: the
/// month starts at local midnight of its first day, whatever DST does.
///
/// #2561 L4 -- the clock is the calendar of the workspace's captured
/// context; a month of a workspace that is not the captured one is refused,
/// never measured on another workspace's (or the device's) midnights.

@ProviderFor(seatCapacityMonth)
final seatCapacityMonthProvider = SeatCapacityMonthFamily._();

/// Seat utilisation of one calendar month, on the workspace clock: the
/// month starts at local midnight of its first day, whatever DST does.
///
/// #2561 L4 -- the clock is the calendar of the workspace's captured
/// context; a month of a workspace that is not the captured one is refused,
/// never measured on another workspace's (or the device's) midnights.

final class SeatCapacityMonthProvider
    extends
        $FunctionalProvider<
          AsyncValue<SeatCapacityKpi>,
          SeatCapacityKpi,
          FutureOr<SeatCapacityKpi>
        >
    with $FutureModifier<SeatCapacityKpi>, $FutureProvider<SeatCapacityKpi> {
  /// Seat utilisation of one calendar month, on the workspace clock: the
  /// month starts at local midnight of its first day, whatever DST does.
  ///
  /// #2561 L4 -- the clock is the calendar of the workspace's captured
  /// context; a month of a workspace that is not the captured one is refused,
  /// never measured on another workspace's (or the device's) midnights.
  SeatCapacityMonthProvider._({
    required SeatCapacityMonthFamily super.from,
    required (String, int, int) super.argument,
  }) : super(
         retry: kpiRetry,
         name: r'seatCapacityMonthProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$seatCapacityMonthHash();

  @override
  String toString() {
    return r'seatCapacityMonthProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<SeatCapacityKpi> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<SeatCapacityKpi> create(Ref ref) {
    final argument = this.argument as (String, int, int);
    return seatCapacityMonth(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is SeatCapacityMonthProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$seatCapacityMonthHash() => r'7e39167966d84ff9e4d42021ad534613c88c2367';

/// Seat utilisation of one calendar month, on the workspace clock: the
/// month starts at local midnight of its first day, whatever DST does.
///
/// #2561 L4 -- the clock is the calendar of the workspace's captured
/// context; a month of a workspace that is not the captured one is refused,
/// never measured on another workspace's (or the device's) midnights.

final class SeatCapacityMonthFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<SeatCapacityKpi>,
          (String, int, int)
        > {
  SeatCapacityMonthFamily._()
    : super(
        retry: kpiRetry,
        name: r'seatCapacityMonthProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// Seat utilisation of one calendar month, on the workspace clock: the
  /// month starts at local midnight of its first day, whatever DST does.
  ///
  /// #2561 L4 -- the clock is the calendar of the workspace's captured
  /// context; a month of a workspace that is not the captured one is refused,
  /// never measured on another workspace's (or the device's) midnights.

  SeatCapacityMonthProvider call(String workspaceId, int year, int month) =>
      SeatCapacityMonthProvider._(
        argument: (workspaceId, year, month),
        from: this,
      );

  @override
  String toString() => r'seatCapacityMonthProvider';
}
