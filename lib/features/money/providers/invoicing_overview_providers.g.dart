// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invoicing_overview_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The invoicing overview (issuers only — callers gate on canIssue).
///
///  * TO INVOICE: every active non-kiosk member, and whoever left and was there in it, whose PREVIOUS month
///    derives positions and has no non-voided invoice covering it.
///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
///    (re-derived) is still positive; the live amount is what is shown
///    as outstanding. Legacy invoices without a period fall back to
///    their stored total.
///
/// The provider re-evaluates when the archive changes (issue/void/replace
/// all invalidate invoicesProvider); the bills come from [MonthBills].

@ProviderFor(invoicingOverview)
final invoicingOverviewProvider = InvoicingOverviewProvider._();

/// The invoicing overview (issuers only — callers gate on canIssue).
///
///  * TO INVOICE: every active non-kiosk member, and whoever left and was there in it, whose PREVIOUS month
///    derives positions and has no non-voided invoice covering it.
///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
///    (re-derived) is still positive; the live amount is what is shown
///    as outstanding. Legacy invoices without a period fall back to
///    their stored total.
///
/// The provider re-evaluates when the archive changes (issue/void/replace
/// all invalidate invoicesProvider); the bills come from [MonthBills].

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
  ///  * TO INVOICE: every active non-kiosk member, and whoever left and was there in it, whose PREVIOUS month
  ///    derives positions and has no non-voided invoice covering it.
  ///  * OPEN: non-voided, non-replaced invoices whose month's LIVE solde
  ///    (re-derived) is still positive; the live amount is what is shown
  ///    as outstanding. Legacy invoices without a period fall back to
  ///    their stored total.
  ///
  /// The provider re-evaluates when the archive changes (issue/void/replace
  /// all invalidate invoicesProvider); the bills come from [MonthBills].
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

String _$invoicingOverviewHash() => r'53db169f6b7ebf3d1f63c974d9c4eb286aa9ab81';
