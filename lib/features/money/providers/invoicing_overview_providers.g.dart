// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invoicing_overview_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The invoicing overview (issuers only — callers gate on canIssue).
///
///  * TO INVOICE: every active non-kiosk member whose PREVIOUS month
///    derives positions and has no non-voided invoice covering it.
///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
///    (re-derived) is still positive; the live amount is what is shown
///    as outstanding. Legacy invoices without a period fall back to
///    their stored total.
///
/// Derivations run in parallel; the provider re-evaluates when the
/// archive changes (issue/void/replace all invalidate invoicesProvider).

@ProviderFor(invoicingOverview)
final invoicingOverviewProvider = InvoicingOverviewProvider._();

/// The invoicing overview (issuers only — callers gate on canIssue).
///
///  * TO INVOICE: every active non-kiosk member whose PREVIOUS month
///    derives positions and has no non-voided invoice covering it.
///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
///    (re-derived) is still positive; the live amount is what is shown
///    as outstanding. Legacy invoices without a period fall back to
///    their stored total.
///
/// Derivations run in parallel; the provider re-evaluates when the
/// archive changes (issue/void/replace all invalidate invoicesProvider).

final class InvoicingOverviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<InvoicingOverview>,
          InvoicingOverview,
          FutureOr<InvoicingOverview>
        >
    with
        $FutureModifier<InvoicingOverview>,
        $FutureProvider<InvoicingOverview> {
  /// The invoicing overview (issuers only — callers gate on canIssue).
  ///
  ///  * TO INVOICE: every active non-kiosk member whose PREVIOUS month
  ///    derives positions and has no non-voided invoice covering it.
  ///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
  ///    (re-derived) is still positive; the live amount is what is shown
  ///    as outstanding. Legacy invoices without a period fall back to
  ///    their stored total.
  ///
  /// Derivations run in parallel; the provider re-evaluates when the
  /// archive changes (issue/void/replace all invalidate invoicesProvider).
  InvoicingOverviewProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'invoicingOverviewProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoicingOverviewHash();

  @$internal
  @override
  $FutureProviderElement<InvoicingOverview> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<InvoicingOverview> create(Ref ref) {
    return invoicingOverview(ref);
  }
}

String _$invoicingOverviewHash() => r'3e5d52bc7d52d2fe6c3336112a9e4fec6eef6feb';

/// #4946 -- [memberId]'s [period] in [workspaceId], read once and kept until another part of the month is left to
/// invoice, changes may have been missed, the business changes, or a retry or the moment of issuing invalidates it:
/// keyed by the workspace, so a read of another workspace never answers this one.
/// #4947 -- what is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
/// usage, and never proposes the subscription again.

@ProviderFor(memberMonthPreview)
final memberMonthPreviewProvider = MemberMonthPreviewFamily._();

/// #4946 -- [memberId]'s [period] in [workspaceId], read once and kept until another part of the month is left to
/// invoice, changes may have been missed, the business changes, or a retry or the moment of issuing invalidates it:
/// keyed by the workspace, so a read of another workspace never answers this one.
/// #4947 -- what is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
/// usage, and never proposes the subscription again.

final class MemberMonthPreviewProvider
    extends
        $FunctionalProvider<
          AsyncValue<MemberMonthPreview>,
          MemberMonthPreview,
          FutureOr<MemberMonthPreview>
        >
    with
        $FutureModifier<MemberMonthPreview>,
        $FutureProvider<MemberMonthPreview> {
  /// #4946 -- [memberId]'s [period] in [workspaceId], read once and kept until another part of the month is left to
  /// invoice, changes may have been missed, the business changes, or a retry or the moment of issuing invalidates it:
  /// keyed by the workspace, so a read of another workspace never answers this one.
  /// #4947 -- what is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
  /// usage, and never proposes the subscription again.
  MemberMonthPreviewProvider._({
    required MemberMonthPreviewFamily super.from,
    required (String, String, String) super.argument,
  }) : super(
         retry: null,
         name: r'memberMonthPreviewProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$memberMonthPreviewHash();

  @override
  String toString() {
    return r'memberMonthPreviewProvider'
        ''
        '$argument';
  }

  @$internal
  @override
  $FutureProviderElement<MemberMonthPreview> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<MemberMonthPreview> create(Ref ref) {
    final argument = this.argument as (String, String, String);
    return memberMonthPreview(ref, argument.$1, argument.$2, argument.$3);
  }

  @override
  bool operator ==(Object other) {
    return other is MemberMonthPreviewProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$memberMonthPreviewHash() =>
    r'896efe74ae4444c4254c209cf3952e5680f3de1b';

/// #4946 -- [memberId]'s [period] in [workspaceId], read once and kept until another part of the month is left to
/// invoice, changes may have been missed, the business changes, or a retry or the moment of issuing invalidates it:
/// keyed by the workspace, so a read of another workspace never answers this one.
/// #4947 -- what is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
/// usage, and never proposes the subscription again.

final class MemberMonthPreviewFamily extends $Family
    with
        $FunctionalFamilyOverride<
          FutureOr<MemberMonthPreview>,
          (String, String, String)
        > {
  MemberMonthPreviewFamily._()
    : super(
        retry: null,
        name: r'memberMonthPreviewProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// #4946 -- [memberId]'s [period] in [workspaceId], read once and kept until another part of the month is left to
  /// invoice, changes may have been missed, the business changes, or a retry or the moment of issuing invalidates it:
  /// keyed by the workspace, so a read of another workspace never answers this one.
  /// #4947 -- what is still to invoice, by the server's rule: a month whose subscription went ahead still lists its
  /// usage, and never proposes the subscription again.

  MemberMonthPreviewProvider call(
    String workspaceId,
    String period,
    String memberId,
  ) => MemberMonthPreviewProvider._(
    argument: (workspaceId, period, memberId),
    from: this,
  );

  @override
  String toString() => r'memberMonthPreviewProvider';
}
