// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'month_bills_provider.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
/// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.

@ProviderFor(MonthBills)
final monthBillsProvider = MonthBillsFamily._();

/// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
/// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.
final class MonthBillsProvider
    extends $NotifierProvider<MonthBills, MonthBillsKept> {
  /// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
  /// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.
  MonthBillsProvider._({
    required MonthBillsFamily super.from,
    required (String, String) super.argument,
  }) : super(
         retry: null,
         name: r'monthBillsProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$monthBillsHash();

  @override
  String toString() {
    return r'monthBillsProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  MonthBills create() => MonthBills();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(MonthBillsKept value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<MonthBillsKept>(value),
    );
  }

  @override
  bool operator ==(Object other) {
    return other is MonthBillsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$monthBillsHash() => r'fe74fa69e413998028fcfe4f12ce421420dceb9f';

/// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
/// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.

final class MonthBillsFamily extends $Family
    with
        $ClassFamilyOverride<
          MonthBills,
          MonthBillsKept,
          MonthBillsKept,
          MonthBillsKept,
          (String, String)
        > {
  MonthBillsFamily._()
    : super(
        retry: null,
        name: r'monthBillsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
  /// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.

  MonthBillsProvider call(String workspaceId, String period) =>
      MonthBillsProvider._(argument: (workspaceId, period), from: this);

  @override
  String toString() => r'monthBillsProvider';
}

/// The bills of [period] in the business [workspaceId], each kept until another part of the month is left to invoice,
/// the business changes, changes may have been missed, or [forget] or [forgetChanged] drops it.

abstract class _$MonthBills extends $Notifier<MonthBillsKept> {
  late final _$args = ref.$arg as (String, String);
  String get workspaceId => _$args.$1;
  String get period => _$args.$2;

  MonthBillsKept build(String workspaceId, String period);
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<MonthBillsKept, MonthBillsKept>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<MonthBillsKept, MonthBillsKept>,
              MonthBillsKept,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, () => build(_$args.$1, _$args.$2));
  }
}
