// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'month_settlement_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The settlement of [memberId]'s month [period] ('yyyy-MM'), null while no invoice covers it. What of the month no
/// document holds comes from the lines the next bill is made of; when these cannot be read, the settlement says so
/// ([PeriodSettlement.unbilled] is null) and the documents are still answered. Read again after every change of an
/// invoice, a payment, a booking or an entry of the account.

@ProviderFor(monthSettlement)
final monthSettlementProvider = MonthSettlementFamily._();

/// The settlement of [memberId]'s month [period] ('yyyy-MM'), null while no invoice covers it. What of the month no
/// document holds comes from the lines the next bill is made of; when these cannot be read, the settlement says so
/// ([PeriodSettlement.unbilled] is null) and the documents are still answered. Read again after every change of an
/// invoice, a payment, a booking or an entry of the account.

final class MonthSettlementProvider
    extends
        $FunctionalProvider<
          AsyncValue<PeriodSettlement?>,
          PeriodSettlement?,
          FutureOr<PeriodSettlement?>
        >
    with
        $FutureModifier<PeriodSettlement?>,
        $FutureProvider<PeriodSettlement?> {
  /// The settlement of [memberId]'s month [period] ('yyyy-MM'), null while no invoice covers it. What of the month no
  /// document holds comes from the lines the next bill is made of; when these cannot be read, the settlement says so
  /// ([PeriodSettlement.unbilled] is null) and the documents are still answered. Read again after every change of an
  /// invoice, a payment, a booking or an entry of the account.
  MonthSettlementProvider._({
    required MonthSettlementFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'monthSettlementProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$monthSettlementHash();

  @override
  String toString() {
    return r'monthSettlementProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<PeriodSettlement?> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<PeriodSettlement?> create(Ref ref) {
    final argument = this.argument as (String, String);
    return monthSettlement(ref, argument.$1, argument.$2);
  }

  @override
  bool operator ==(Object other) {
    return other is MonthSettlementProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$monthSettlementHash() => r'd2d45312f8246079961888b394cf7d787a3f3523';

/// The settlement of [memberId]'s month [period] ('yyyy-MM'), null while no invoice covers it. What of the month no
/// document holds comes from the lines the next bill is made of; when these cannot be read, the settlement says so
/// ([PeriodSettlement.unbilled] is null) and the documents are still answered. Read again after every change of an
/// invoice, a payment, a booking or an entry of the account.

final class MonthSettlementFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<PeriodSettlement?>,
          (String, String)
        > {
  MonthSettlementFamily._()
    : super(
        retry: null,
        name: r'monthSettlementProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// The settlement of [memberId]'s month [period] ('yyyy-MM'), null while no invoice covers it. What of the month no
  /// document holds comes from the lines the next bill is made of; when these cannot be read, the settlement says so
  /// ([PeriodSettlement.unbilled] is null) and the documents are still answered. Read again after every change of an
  /// invoice, a payment, a booking or an entry of the account.

  MonthSettlementProvider call(String memberId, String period) =>
      MonthSettlementProvider._(argument: (memberId, period), from: this);

  @override
  String toString() => r'monthSettlementProvider';
}
