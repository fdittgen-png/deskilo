// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'invoice_book_providers.dart';

// **************************************************************************
// RiverpodGenerator
// **************************************************************************

// GENERATED CODE - DO NOT MODIFY BY HAND
// ignore_for_file: type=lint, type=warning
/// The invoice archive (0060): RLS scopes rows — members their own,
/// admins the whole workspace.

@ProviderFor(invoices)
final invoicesProvider = InvoicesProvider._();

/// The invoice archive (0060): RLS scopes rows — members their own,
/// admins the whole workspace.

final class InvoicesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<Invoice>>,
          List<Invoice>,
          FutureOr<List<Invoice>>
        >
    with $FutureModifier<List<Invoice>>, $FutureProvider<List<Invoice>> {
  /// The invoice archive (0060): RLS scopes rows — members their own,
  /// admins the whole workspace.
  InvoicesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'invoicesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoicesHash();

  @$internal
  @override
  $FutureProviderElement<List<Invoice>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<Invoice>> create(Ref ref) {
    return invoices(ref);
  }
}

String _$invoicesHash() => r'08e1e86a0ebf46a0027fe9cc20c5dd29f2fc3126';

/// Invoice-PDF template of the active workspace (#454); empty while no
/// workspace is selected. The renderer additionally gates on the
/// invoicePdfTemplate feature flag at the call site.

@ProviderFor(invoicePdfTemplate)
final invoicePdfTemplateProvider = InvoicePdfTemplateProvider._();

/// Invoice-PDF template of the active workspace (#454); empty while no
/// workspace is selected. The renderer additionally gates on the
/// invoicePdfTemplate feature flag at the call site.

final class InvoicePdfTemplateProvider
    extends
        $FunctionalProvider<
          AsyncValue<InvoicePdfTemplate>,
          InvoicePdfTemplate,
          FutureOr<InvoicePdfTemplate>
        >
    with
        $FutureModifier<InvoicePdfTemplate>,
        $FutureProvider<InvoicePdfTemplate> {
  /// Invoice-PDF template of the active workspace (#454); empty while no
  /// workspace is selected. The renderer additionally gates on the
  /// invoicePdfTemplate feature flag at the call site.
  InvoicePdfTemplateProvider._()
    : super(
        from: null,
        argument: null,
        retry: noPolicyRetry,
        name: r'invoicePdfTemplateProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoicePdfTemplateHash();

  @$internal
  @override
  $FutureProviderElement<InvoicePdfTemplate> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<InvoicePdfTemplate> create(Ref ref) {
    return invoicePdfTemplate(ref);
  }
}

String _$invoicePdfTemplateHash() =>
    r'57e0cbc324186ddf5903a584bd0e71e9ac9b4ce0';

/// The workspace's report-image library (#488) — the names templates
/// can reference with `![name]`.

@ProviderFor(reportImages)
final reportImagesProvider = ReportImagesProvider._();

/// The workspace's report-image library (#488) — the names templates
/// can reference with `![name]`.

final class ReportImagesProvider
    extends
        $FunctionalProvider<
          AsyncValue<List<String>>,
          List<String>,
          FutureOr<List<String>>
        >
    with $FutureModifier<List<String>>, $FutureProvider<List<String>> {
  /// The workspace's report-image library (#488) — the names templates
  /// can reference with `![name]`.
  ReportImagesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'reportImagesProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$reportImagesHash();

  @$internal
  @override
  $FutureProviderElement<List<String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<List<String>> create(Ref ref) {
    return reportImages(ref);
  }
}

String _$reportImagesHash() => r'dca9a62e5c4dd2a9251115d92dcb4570f15fd88f';

/// One library image's bytes, cached per name (#488).

@ProviderFor(reportImageBytes)
final reportImageBytesProvider = ReportImageBytesFamily._();

/// One library image's bytes, cached per name (#488).

final class ReportImageBytesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Uint8List?>,
          Uint8List?,
          FutureOr<Uint8List?>
        >
    with $FutureModifier<Uint8List?>, $FutureProvider<Uint8List?> {
  /// One library image's bytes, cached per name (#488).
  ReportImageBytesProvider._({
    required ReportImageBytesFamily super.from,
    required String super.argument,
  }) : super(
         retry: null,
         name: r'reportImageBytesProvider',
         isAutoDispose: false,
         dependencies: null,
         $allTransitiveDependencies: null,
       );

  @override
  String debugGetCreateSourceHash() => _$reportImageBytesHash();

  @override
  String toString() {
    return r'reportImageBytesProvider'
        ''
        '($argument)';
  }

  @$internal
  @override
  $FutureProviderElement<Uint8List?> $createElement($ProviderPointer pointer) =>
      $FutureProviderElement(pointer);

  @override
  FutureOr<Uint8List?> create(Ref ref) {
    final argument = this.argument as String;
    return reportImageBytes(ref, argument);
  }

  @override
  bool operator ==(Object other) {
    return other is ReportImageBytesProvider && other.argument == argument;
  }

  @override
  int get hashCode {
    return argument.hashCode;
  }
}

String _$reportImageBytesHash() => r'aef59da402cb26d7718c1ee38f24aabdc1b4aea1';

/// One library image's bytes, cached per name (#488).

final class ReportImageBytesFamily extends $Family
    with $FunctionalFamilyOverride<FutureOr<Uint8List?>, String> {
  ReportImageBytesFamily._()
    : super(
        retry: null,
        name: r'reportImageBytesProvider',
        dependencies: null,
        $allTransitiveDependencies: null,
        isAutoDispose: false,
      );

  /// One library image's bytes, cached per name (#488).

  ReportImageBytesProvider call(String name) =>
      ReportImageBytesProvider._(argument: name, from: this);

  @override
  String toString() => r'reportImageBytesProvider';
}

/// Dunning policy of the active workspace (#472); defaults while none
/// is stored. The Open tab derives reminder suggestions from it.

@ProviderFor(dunningRules)
final dunningRulesProvider = DunningRulesProvider._();

/// Dunning policy of the active workspace (#472); defaults while none
/// is stored. The Open tab derives reminder suggestions from it.

final class DunningRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<DunningRules>,
          DunningRules,
          FutureOr<DunningRules>
        >
    with $FutureModifier<DunningRules>, $FutureProvider<DunningRules> {
  /// Dunning policy of the active workspace (#472); defaults while none
  /// is stored. The Open tab derives reminder suggestions from it.
  DunningRulesProvider._()
    : super(
        from: null,
        argument: null,
        retry: noPolicyRetry,
        name: r'dunningRulesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$dunningRulesHash();

  @$internal
  @override
  $FutureProviderElement<DunningRules> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<DunningRules> create(Ref ref) {
    return dunningRules(ref);
  }
}

String _$dunningRulesHash() => r'9a3edf8a86f8647610a91955f51baaf6f4e549cd';

/// #802 — when the two automatic invoice runs happen; defaults while
/// nothing is stored, which is what every workspace starts with.

@ProviderFor(billingRules)
final billingRulesProvider = BillingRulesProvider._();

/// #802 — when the two automatic invoice runs happen; defaults while
/// nothing is stored, which is what every workspace starts with.

final class BillingRulesProvider
    extends
        $FunctionalProvider<
          AsyncValue<BillingRules>,
          BillingRules,
          FutureOr<BillingRules>
        >
    with $FutureModifier<BillingRules>, $FutureProvider<BillingRules> {
  /// #802 — when the two automatic invoice runs happen; defaults while
  /// nothing is stored, which is what every workspace starts with.
  BillingRulesProvider._()
    : super(
        from: null,
        argument: null,
        retry: noPolicyRetry,
        name: r'billingRulesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$billingRulesHash();

  @$internal
  @override
  $FutureProviderElement<BillingRules> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<BillingRules> create(Ref ref) {
    return billingRules(ref);
  }
}

String _$billingRulesHash() => r'cbb741e58a183646d354d30ac1c3107b95a69005';

/// #1913 — invoiceId → reason of its active dunning hold.

@ProviderFor(dunningHolds)
final dunningHoldsProvider = DunningHoldsProvider._();

/// #1913 — invoiceId → reason of its active dunning hold.

final class DunningHoldsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, String>>,
          Map<String, String>,
          FutureOr<Map<String, String>>
        >
    with
        $FutureModifier<Map<String, String>>,
        $FutureProvider<Map<String, String>> {
  /// #1913 — invoiceId → reason of its active dunning hold.
  DunningHoldsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'dunningHoldsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$dunningHoldsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, String>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, String>> create(Ref ref) {
    return dunningHolds(ref);
  }
}

String _$dunningHoldsHash() => r'0716c9fbb595f81252c067ea83a26d6c8f37f78d';

/// invoiceId → its payment match (0067) — the invoice lifecycle state.

@ProviderFor(invoiceMatches)
final invoiceMatchesProvider = InvoiceMatchesProvider._();

/// invoiceId → its payment match (0067) — the invoice lifecycle state.

final class InvoiceMatchesProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, InvoiceMatch>>,
          Map<String, InvoiceMatch>,
          FutureOr<Map<String, InvoiceMatch>>
        >
    with
        $FutureModifier<Map<String, InvoiceMatch>>,
        $FutureProvider<Map<String, InvoiceMatch>> {
  /// invoiceId → its payment match (0067) — the invoice lifecycle state.
  InvoiceMatchesProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'invoiceMatchesProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoiceMatchesHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, InvoiceMatch>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, InvoiceMatch>> create(Ref ref) {
    return invoiceMatches(ref);
  }
}

String _$invoiceMatchesHash() => r'891a51c499a0be1c86e1c839fcb308faf819beba';

/// The parts in which each credit note was given back, by credit note.

@ProviderFor(creditNoteRefunds)
final creditNoteRefundsProvider = CreditNoteRefundsProvider._();

/// The parts in which each credit note was given back, by credit note.

final class CreditNoteRefundsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, List<CreditNoteRefund>>>,
          Map<String, List<CreditNoteRefund>>,
          FutureOr<Map<String, List<CreditNoteRefund>>>
        >
    with
        $FutureModifier<Map<String, List<CreditNoteRefund>>>,
        $FutureProvider<Map<String, List<CreditNoteRefund>>> {
  /// The parts in which each credit note was given back, by credit note.
  CreditNoteRefundsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'creditNoteRefundsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$creditNoteRefundsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, List<CreditNoteRefund>>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, List<CreditNoteRefund>>> create(Ref ref) {
    return creditNoteRefunds(ref);
  }
}

String _$creditNoteRefundsHash() => r'f9e0ff71515afd696c065be7d6d34345b56facd3';

/// invoiceId → reminder count + last instant (0066), for the archive
/// badges.

@ProviderFor(invoiceReminders)
final invoiceRemindersProvider = InvoiceRemindersProvider._();

/// invoiceId → reminder count + last instant (0066), for the archive
/// badges.

final class InvoiceRemindersProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, ({int count, DateTime last})>>,
          Map<String, ({int count, DateTime last})>,
          FutureOr<Map<String, ({int count, DateTime last})>>
        >
    with
        $FutureModifier<Map<String, ({int count, DateTime last})>>,
        $FutureProvider<Map<String, ({int count, DateTime last})>> {
  /// invoiceId → reminder count + last instant (0066), for the archive
  /// badges.
  InvoiceRemindersProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'invoiceRemindersProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoiceRemindersHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, ({int count, DateTime last})>>
  $createElement($ProviderPointer pointer) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, ({int count, DateTime last})>> create(Ref ref) {
    return invoiceReminders(ref);
  }
}

String _$invoiceRemindersHash() => r'4761da0a243894c3c04d4deacd32647cfedfdef0';

/// Whether this workspace can SEND an e-invoice (0073) — the affordance
/// only shows when the owner has configured a platform and the function is
/// deployed.

@ProviderFor(eInvoiceGateway)
final eInvoiceGatewayProvider = EInvoiceGatewayProvider._();

/// Whether this workspace can SEND an e-invoice (0073) — the affordance
/// only shows when the owner has configured a platform and the function is
/// deployed.

final class EInvoiceGatewayProvider
    extends
        $FunctionalProvider<
          AsyncValue<EInvoiceGatewayConfig>,
          EInvoiceGatewayConfig,
          FutureOr<EInvoiceGatewayConfig>
        >
    with
        $FutureModifier<EInvoiceGatewayConfig>,
        $FutureProvider<EInvoiceGatewayConfig> {
  /// Whether this workspace can SEND an e-invoice (0073) — the affordance
  /// only shows when the owner has configured a platform and the function is
  /// deployed.
  EInvoiceGatewayProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eInvoiceGatewayProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eInvoiceGatewayHash();

  @$internal
  @override
  $FutureProviderElement<EInvoiceGatewayConfig> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<EInvoiceGatewayConfig> create(Ref ref) {
    return eInvoiceGateway(ref);
  }
}

String _$eInvoiceGatewayHash() => r'8d5dbfd08be515414e765feaaf2f9a7a77f3d45d';

/// The owner-visible state of the platform credentials (0071): non-secret
/// fields plus the NAMES of the secrets that are set.

@ProviderFor(eInvoiceStatus)
final eInvoiceStatusProvider = EInvoiceStatusProvider._();

/// The owner-visible state of the platform credentials (0071): non-secret
/// fields plus the NAMES of the secrets that are set.

final class EInvoiceStatusProvider
    extends
        $FunctionalProvider<
          AsyncValue<EInvoiceProviderStatus>,
          EInvoiceProviderStatus,
          FutureOr<EInvoiceProviderStatus>
        >
    with
        $FutureModifier<EInvoiceProviderStatus>,
        $FutureProvider<EInvoiceProviderStatus> {
  /// The owner-visible state of the platform credentials (0071): non-secret
  /// fields plus the NAMES of the secrets that are set.
  EInvoiceStatusProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'eInvoiceStatusProvider',
        isAutoDispose: true,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$eInvoiceStatusHash();

  @$internal
  @override
  $FutureProviderElement<EInvoiceProviderStatus> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<EInvoiceProviderStatus> create(Ref ref) {
    return eInvoiceStatus(ref);
  }
}

String _$eInvoiceStatusHash() => r'90f665e0e32f0a864bd75645548816a3328275a5';

/// invoiceId → its latest transmission (0071), for the detail sheet's
/// "sent on / accepted by" line.

@ProviderFor(invoiceTransmissions)
final invoiceTransmissionsProvider = InvoiceTransmissionsProvider._();

/// invoiceId → its latest transmission (0071), for the detail sheet's
/// "sent on / accepted by" line.

final class InvoiceTransmissionsProvider
    extends
        $FunctionalProvider<
          AsyncValue<Map<String, InvoiceTransmission>>,
          Map<String, InvoiceTransmission>,
          FutureOr<Map<String, InvoiceTransmission>>
        >
    with
        $FutureModifier<Map<String, InvoiceTransmission>>,
        $FutureProvider<Map<String, InvoiceTransmission>> {
  /// invoiceId → its latest transmission (0071), for the detail sheet's
  /// "sent on / accepted by" line.
  InvoiceTransmissionsProvider._()
    : super(
        from: null,
        argument: null,
        retry: null,
        name: r'invoiceTransmissionsProvider',
        isAutoDispose: false,
        dependencies: null,
        $allTransitiveDependencies: null,
      );

  @override
  String debugGetCreateSourceHash() => _$invoiceTransmissionsHash();

  @$internal
  @override
  $FutureProviderElement<Map<String, InvoiceTransmission>> $createElement(
    $ProviderPointer pointer,
  ) => $FutureProviderElement(pointer);

  @override
  FutureOr<Map<String, InvoiceTransmission>> create(Ref ref) {
    return invoiceTransmissions(ref);
  }
}

String _$invoiceTransmissionsHash() =>
    r'cb49a719cc741aa5f06e99e0c649d4f28f1bf8ea';
