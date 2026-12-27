// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invoicing_wizard_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// #827 — what every active member, and whoever left and may still be invoiced for it, would be invoiced for [period], ALL
/// kinds (the wizard narrows to its run's kind), asked [monthPreviewBatch]
/// people at a time. A member whose bill failed is left out and traced, never
/// a blocked run; a request that fails is the failure of the read, which the
/// wizard says with Try again.

@ProviderFor(wizardPreviews)
final wizardPreviewsProvider = WizardPreviewsFamily._();

/// #827 — what every active member, and whoever left and may still be invoiced for it, would be invoiced for [period], ALL
/// kinds (the wizard narrows to its run's kind), asked [monthPreviewBatch]
/// people at a time. A member whose bill failed is left out and traced, never
/// a blocked run; a request that fails is the failure of the read, which the
/// wizard says with Try again.

final class WizardPreviewsProvider
    extends
        $FunctionalProvider<
          AsyncValue<MonthPreviews>,
          MonthPreviews,
          FutureOr<MonthPreviews>
        >
    with $FutureModifier<MonthPreviews>, $FutureProvider<MonthPreviews> {
  /// #827 — what every active member, and whoever left and may still be invoiced for it, would be invoiced for [period], ALL
  /// kinds (the wizard narrows to its run's kind), asked [monthPreviewBatch]
  /// people at a time. A member whose bill failed is left out and traced, never
  /// a blocked run; a request that fails is the failure of the read, which the
  /// wizard says with Try again.
  WizardPreviewsProvider._({
    required WizardPreviewsFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'wizardPreviewsProvider',
         isAutoDispose: true,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$wizardPreviewsHash();

  @override
  String toString() {
    return r'wizardPreviewsProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<MonthPreviews> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<MonthPreviews> create(Ref ref) {
    final argument = this.argument as String;
    return wizardPreviews(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is WizardPreviewsProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$wizardPreviewsHash() => r'890b84062bd924ed2d9cd1eebce03da51beb0b7a';

/// #827 — what every active member, and whoever left and may still be invoiced for it, would be invoiced for [period], ALL
/// kinds (the wizard narrows to its run's kind), asked [monthPreviewBatch]
/// people at a time. A member whose bill failed is left out and traced, never
/// a blocked run; a request that fails is the failure of the read, which the
/// wizard says with Try again.

final class WizardPreviewsFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<MonthPreviews>, String> {
  WizardPreviewsFamily._()
    : super(
        retry: null,
        name: r'wizardPreviewsProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: true,
      );

  /// #827 — what every active member, and whoever left and may still be invoiced for it, would be invoiced for [period], ALL
  /// kinds (the wizard narrows to its run's kind), asked [monthPreviewBatch]
  /// people at a time. A member whose bill failed is left out and traced, never
  /// a blocked run; a request that fails is the failure of the read, which the
  /// wizard says with Try again.

  WizardPreviewsProvider call(String period) =>
      WizardPreviewsProvider._(argument: period, from: this);

  @override
  String toString() => r'wizardPreviewsProvider';
}

/// #827 — the wizard's session: the run, the step, the tally. Kept
/// alive so a sheet opened from a step (a match, a settlement) returns
/// to the same place with the same numbers.

@ProviderFor(InvoicingWizardController)
final invoicingWizardControllerProvider = InvoicingWizardControllerProvider._();

/// #827 — the wizard's session: the run, the step, the tally. Kept
/// alive so a sheet opened from a step (a match, a settlement) returns
/// to the same place with the same numbers.
final class InvoicingWizardControllerProvider
    extends $NotifierProvider<InvoicingWizardController, WizardState> {
  /// #827 — the wizard's session: the run, the step, the tally. Kept
  /// alive so a sheet opened from a step (a match, a settlement) returns
  /// to the same place with the same numbers.
  InvoicingWizardControllerProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'invoicingWizardControllerProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoicingWizardControllerHash();

  @$internal
  @override
  InvoicingWizardController create() => InvoicingWizardController();

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(WizardState value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<WizardState>(value),
    );
  }
}

String _$invoicingWizardControllerHash() =>
    r'f67e940ad164b23249c78b9945b59ca20c9caea4';

/// #827 — the wizard's session: the run, the step, the tally. Kept
/// alive so a sheet opened from a step (a match, a settlement) returns
/// to the same place with the same numbers.

abstract class _$InvoicingWizardController extends $Notifier<WizardState> {
  WizardState build();
  @$mustCallSuper
  @override
  WhenComplete runBuild() {
    final ref = this.ref as $Ref<WizardState, WizardState>;
    final element =
        ref.element
            as $ClassProviderElement<
              AnyNotifier<WizardState, WizardState>,
              WizardState,
              Object?,
              Object?
            >;
    return element.handleCreate(ref, build);
  }
}
