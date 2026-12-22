// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The seller as every document's letterhead names it, built in one place. A
// business keeps its address in parts (street, post code, city) on its legal
// identity, and an issued invoice froze those parts in its seller party; the
// free text typed before the parts existed only serves where no part was
// given. No other file reads that text for a document
// (test/lint/seller_address_source_test.dart).
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../workspace/domain/workspace.dart';
import 'invoice_issuer_country.dart';
import 'seller_identity.dart';

/// The seller's address on one line, from the first of these that has one:
/// the document's own [seller] party, the text the document froze
/// ([frozenText]), the business's address in parts, the business's old free
/// text. What a document froze comes before the business of today, so a
/// reprint never moves an old invoice to a new address.
///
/// A reader in another country ([readerCountry]) is told the seller's
/// country, by its [countryName].
String sellerAddressOf({
  Workspace? workspace,
  InvoiceParty? seller,
  String frozenText = '',
  String readerCountry = '',
  String Function(String code)? countryName,
}) {
  final candidates = [
    if (seller != null)
      addressLineOf(
        street: seller.street,
        postalCode: seller.postalCode,
        city: seller.city,
        region: seller.subdivision,
        country: seller.country,
      ),
    frozenText.trim(),
    workspace?.addressOnPaper ?? '',
  ];
  final address = candidates.firstWhere((a) => a.isNotEmpty, orElse: () => '');
  final country = (seller?.country ?? workspace?.countryCode ?? '').trim().toUpperCase();
  final reader = readerCountry.trim().toUpperCase();
  final abroad = country.isNotEmpty && reader.isNotEmpty && reader != country;
  if (address.isEmpty || !abroad) return address;
  return '$address, ${countryName?.call(country) ?? country}';
}

/// The seller's address as [invoice] prints it, issued or not: its frozen
/// party first, then [workspace], in the words of [strings].
String invoiceSellerAddress(ReportStrings strings, Invoice invoice, Workspace? workspace) {
  final country = storedIssuerCountry(invoice);
  return sellerAddressOf(
    workspace: workspace,
    // a party that stored no country is laid out as the invoice's issuer
    seller: country.isEmpty ? invoice.sellerParty : invoice.sellerParty?.copyWith(country: country),
    frozenText: invoice.workspaceAddress,
    readerCountry: invoice.buyerParty?.country ?? '',
    countryName: strings.countryName,
  );
}

/// The registration line of an invoice: what it froze ([frozen], else the
/// text [workspace] states today), else the seller's own number, which
/// completes an invoice that froze neither.
String printedRegistration(String country, LegalClauseSnapshot? frozen, InvoiceParty? seller, Workspace? workspace) {
  final own = seller?.legalId.trim() ?? '';
  return sellerRegistrationOf(
    country,
    stated: frozen?.registration ?? InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {}).registration,
    legalId: own.isEmpty ? workspace?.legalId ?? '' : own,
  );
}

/// The address and the registration line under it, for the plain sheet, whose
/// letterhead is one block of text.
String invoiceSellerBlock(ReportStrings strings, Invoice invoice, Workspace? workspace) {
  final country = invoiceIssuerCountry(invoice, businessCountry: workspace?.countryCode ?? '');
  return [
    invoiceSellerAddress(strings, invoice, workspace),
    printedRegistration(country, invoice.legalClauses, invoice.sellerParty, workspace),
  ].where((l) => l.isNotEmpty).join('\n');
}

/// What the letterhead of a document outside the invoices says of the
/// business: its name, address, legal form and numbers. [issued] is an
/// invoice the document reports on (a statement's), whose frozen seller names
/// the business where no [workspace] is at hand.
Map<String, Object?> sellerLetterhead(Workspace? workspace, {Invoice? issued}) {
  final legal = InvoiceLegal.fromJson(workspace?.invoiceLegal ?? const {});
  final party = workspace == null ? issued?.sellerParty : null;
  final country = workspace?.countryCode ?? party?.country ?? '';
  final legalId = workspace?.legalId ?? party?.legalId ?? '';
  final identity = sellerIdentityOf(
    country,
    vatId: workspace?.vatId ?? party?.vatId ?? '',
    legalId: legalId,
  );
  return {
    'workspace': workspace?.name ?? issued?.workspaceName ?? '',
    'workspace_address': sellerAddressOf(
      workspace: workspace,
      seller: party,
      frozenText: workspace == null ? issued?.workspaceAddress ?? '' : '',
    ),
    'seller_legal_form': legal.legalForm,
    'seller_registration': sellerRegistrationOf(country, stated: legal.registration, legalId: legalId),
    'seller_vat_id': identity.vatId,
    'seller_legal_id': identity.legalId,
  };
}

/// The site a document concerns, when it is not the default one.
String siteNameOf(Invoice invoice) {
  final seller = invoice.sellerParty;
  return seller == null || seller.siteDefault ? '' : seller.site;
}

/// That site's address on one line, '' at the default site.
String siteAddressOf(Invoice invoice) {
  final seller = invoice.sellerParty;
  if (seller == null || seller.siteDefault) return '';
  // in the order of the site's country, written as given
  return [
    seller.street.trim(),
    ...postalLayoutOf(seller.country).render(
      postalCode: seller.postalCode,
      city: seller.city,
      region: seller.subdivision,
      capitals: false,
    ),
  ].where((l) => l.isNotEmpty).join(', ');
}

/// What a business has stored about itself as a seller: the facts of its legal
/// identity, for a form that asks some of them and writes the others back.
typedef StoredSeller = ({
  String workspaceId,
  String country,

  /// Whether somebody answered the question about VAT.
  bool regimeAnswered,
  String vatRegime,
  String vatId,
  String legalId,
  String taxExemptionReason,
  String street,
  String postalCode,
  String city,
  String vatAccount,
  Map<String, Object?> invoiceLegal,
});

/// The seller as [workspace] stores it. A business that never gave its address
/// in parts has its old free text as the street, so a person completes it
/// rather than types it again.
StoredSeller storedSellerOf(Workspace workspace) => (
  workspaceId: workspace.id,
  country: workspace.countryCode,
  regimeAnswered: workspace.vatRegimeConfirmedAt != null,
  vatRegime: workspace.vatRegime,
  vatId: workspace.vatId.trim(),
  legalId: workspace.legalId.trim(),
  taxExemptionReason: workspace.taxExemptionReason,
  street: workspace.street.isEmpty && workspace.postalCode.isEmpty && workspace.city.isEmpty
      ? workspace.addressOnPaper
      : workspace.street,
  postalCode: workspace.postalCode,
  city: workspace.city,
  vatAccount: workspace.vatAccount,
  invoiceLegal: workspace.invoiceLegal,
);
