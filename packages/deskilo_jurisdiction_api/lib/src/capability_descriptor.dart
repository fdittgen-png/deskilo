// SPDX-License-Identifier: AGPL-3.0-or-later

/// The version of the VAT filing contract. An implementation declares the one it was
/// written against; the host refuses (and a lint pins) a mismatch. Bumped
/// when a type of this package changes in a way an implementation can see.
///
/// 2 (#3332): the context carries the filled form boxes, which an extracted
/// add-on reads instead of reaching for the tax reference of the application.
const String jurisdictionContractVersion = '2';

/// The version of the invoice profile contract (`InvoiceProfileContribution`,
/// `InvoiceDocumentContext`), versioned apart from the VAT filing contract: a
/// new capability is additive and must not make the compatible VAT add-ons
/// refuse (ADR 0050 §4: a version moves for breaking changes only).
const String invoiceProfileContractVersion = '1';

/// The version of the invoice mentions contract (`InvoiceMentionsContribution`,
/// `InvoiceMentionContext`), versioned apart from the others for the same
/// reason: a new capability is additive (ADR 0050 §4).
const String invoiceMentionsContractVersion = '1';

/// The version of the archive contract (`ArchiveContribution`): what a
/// country's yearly archive must carry. Its own capability, so it is versioned
/// apart (ADR 0050 §4).
const String archiveContractVersion = '1';

/// The version of the accounting format contract
/// (`AccountingFormatContribution`): what a country's accounting export format
/// declares about itself (its chart's country, its journal codes). Its own
/// capability, so it is versioned apart (ADR 0050 §4).
const String accountingFormatContractVersion = '1';

/// The version of the registers contract (`RegisterContribution`): the
/// registers of issued invoices a country's law asks beside the return. Its own
/// capability, so it is versioned apart (ADR 0050 §4).
const String registersContractVersion = '1';

/// The version of the payment slip contract (`PaymentSlipContribution`): the
/// slip a country's invoice carries (Switzerland's QR bill). Its own
/// capability, so it is versioned apart (ADR 0050 §4).
const String paymentSlipContractVersion = '1';

/// The version of the postal layout contract (`PostalLayoutContribution`): how
/// a country writes the lines of an address. Its own capability, so it is
/// versioned apart (ADR 0050 §4).
const String postalLayoutContractVersion = '1';

/// The version of the bank statement contract (`BankStatementContribution`):
/// how a country's banks name accounts and movements in their files. Its own
/// capability, so it is versioned apart (ADR 0050 §4).
const String bankStatementContractVersion = '1';

/// Who provides a capability and at which versions. Data, not behaviour: it
/// travels with every artifact as provenance.
class CapabilityDescriptor {
  const CapabilityDescriptor({
    required this.moduleId,
    required this.implementationVersion,
    required this.contractVersion,
    required this.formatVersion,
    required this.capabilityId,
  });

  /// The add-on that implements it (`fr.vat_filing`).
  final String moduleId;

  /// The implementation's own version: bumped when what it writes changes.
  final String implementationVersion;

  /// The [jurisdictionContractVersion] it was written against.
  final String contractVersion;

  /// The version of the file format or profile it writes (the authority's
  /// schema, a form layout year).
  final String formatVersion;

  /// The EXISTING identifier of the capability or format it provides
  /// (`vat_filing.FR`): never a new name for something already named.
  final String capabilityId;

  /// The country the capability id names (`vat_filing.FR` -> `FR`).
  String get country => capabilityId.substring(capabilityId.lastIndexOf('.') + 1);

  /// The facts a [GeneratedArtifact] records about its producer.
  Map<String, String> toProvenance() => {
    'module_id': moduleId,
    'implementation_version': implementationVersion,
    'contract_version': contractVersion,
    'format_version': formatVersion,
    'capability_id': capabilityId,
  };
}
