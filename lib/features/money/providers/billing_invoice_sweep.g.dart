// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'billing_invoice_sweep.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// Whether the business charges its members fees by invoice, so that its
/// papers speak of members and memberships.

@ProviderFor(membershipFeesInvoiced)
final membershipFeesInvoicedProvider = MembershipFeesInvoicedProvider._();

/// Whether the business charges its members fees by invoice, so that its
/// papers speak of members and memberships.

final class MembershipFeesInvoicedProvider
    extends $FunctionalProvider<bool, bool, bool>
    with $Provider<bool> {
  /// Whether the business charges its members fees by invoice, so that its
  /// papers speak of members and memberships.
  MembershipFeesInvoicedProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'membershipFeesInvoicedProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$membershipFeesInvoicedHash();

  @$internal
  @override
  $ProviderElement<bool> $createElement($ProviderPointer pointer) =>
      $ProviderElement(pointer);

  @override
  bool create(Ref ref) {
    return membershipFeesInvoiced(ref);
  }

  /// {@macro riverpod.override_with_value}
  Override overrideWithValue(bool value) {
    return $ProviderOverride(
      origin: this,
      providerOverride: $SyncValueProvider<bool>(value),
    );
  }
}

String _$membershipFeesInvoicedHash() =>
    r'2b3cd30a43c2e13c7d63133c3f875ba597aa9146';

/// #816 — the client-side clock for the billing cycle (#802): the first
/// issuer who opens Finances in a session runs `sweep_billing_invoices`
/// for the workspace, exactly as the reminder sweep runs (#726). The
/// sweep is idempotent (one invoice per member and month), so it costs
/// nothing when the cron already ran — and a workspace without pg_cron
/// still gets its subscription and usage invoices.

@ProviderFor(billingInvoiceSweep)
final billingInvoiceSweepProvider = BillingInvoiceSweepFamily._();

/// #816 — the client-side clock for the billing cycle (#802): the first
/// issuer who opens Finances in a session runs `sweep_billing_invoices`
/// for the workspace, exactly as the reminder sweep runs (#726). The
/// sweep is idempotent (one invoice per member and month), so it costs
/// nothing when the cron already ran — and a workspace without pg_cron
/// still gets its subscription and usage invoices.

final class BillingInvoiceSweepProvider
    extends $FunctionalProvider<AsyncValue<int>, int, FutureOr<int>>
    with $FutureModifier<int>, $FutureProvider<int> {
  /// #816 — the client-side clock for the billing cycle (#802): the first
  /// issuer who opens Finances in a session runs `sweep_billing_invoices`
  /// for the workspace, exactly as the reminder sweep runs (#726). The
  /// sweep is idempotent (one invoice per member and month), so it costs
  /// nothing when the cron already ran — and a workspace without pg_cron
  /// still gets its subscription and usage invoices.
  BillingInvoiceSweepProvider._({
    required BillingInvoiceSweepFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'billingInvoiceSweepProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$billingInvoiceSweepHash();

  @override
  String toString() {
    return r'billingInvoiceSweepProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<int> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<int> create(Ref ref) {
    final argument = this.argument as String;
    return billingInvoiceSweep(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is BillingInvoiceSweepProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$billingInvoiceSweepHash() =>
    r'52d67565161dbf7414229f4653e40ed7884f6b87';

/// #816 — the client-side clock for the billing cycle (#802): the first
/// issuer who opens Finances in a session runs `sweep_billing_invoices`
/// for the workspace, exactly as the reminder sweep runs (#726). The
/// sweep is idempotent (one invoice per member and month), so it costs
/// nothing when the cron already ran — and a workspace without pg_cron
/// still gets its subscription and usage invoices.

final class BillingInvoiceSweepFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<int>, String> {
  BillingInvoiceSweepFamily._()
    : super(
        retry: null,
        name: r'billingInvoiceSweepProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// #816 — the client-side clock for the billing cycle (#802): the first
  /// issuer who opens Finances in a session runs `sweep_billing_invoices`
  /// for the workspace, exactly as the reminder sweep runs (#726). The
  /// sweep is idempotent (one invoice per member and month), so it costs
  /// nothing when the cron already ran — and a workspace without pg_cron
  /// still gets its subscription and usage invoices.

  BillingInvoiceSweepProvider call(String workspaceId) =>
      BillingInvoiceSweepProvider._(argument: workspaceId, from: this);

  @override
  String toString() => r'billingInvoiceSweepProvider';
}
