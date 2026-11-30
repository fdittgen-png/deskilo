// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- what Canadian law adds to an invoice: the registrant's
// numbers (ETA s. 169(4); the Act respecting the QST, s. 425), in both
// languages -- the customer's decides which is read, the law asks for the
// number. Moved from the invoice model, text unchanged.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:deskilo_jurisdiction_standards/deskilo_jurisdiction_standards.dart'
    show formatCanadianRegistration, isValidCanadianBn, isValidQstNumber;

/// Bumped in the same commit as any change of the lines this add-on states.
const caInvoiceMentionsImplementationVersion = '2';

/// The Canadian invoice mentions.
class CaInvoiceMentions extends InvoiceMentionsContribution {
  const CaInvoiceMentions();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'ca.invoice_mentions',
    implementationVersion: caInvoiceMentionsImplementationVersion,
    contractVersion: invoiceMentionsContractVersion,
    formatVersion: 'eta-169-4',
    capabilityId: 'invoice_mentions.CA',
  );

  @override
  String get profileFamily => 'ca';

  /// A Canadian business number prints as `123456789 RT0001`.
  @override
  String formatSellerVatId(String id) =>
      isValidCanadianBn(id) ? formatCanadianRegistration(id) : id;

  /// Revenu Québec's number prints as `1234567890 TQ0001`.
  @override
  String formatSellerLegalId(String id) =>
      isValidQstNumber(id) ? formatCanadianRegistration(id) : id;

  @override
  String get legalFormsSource => 'Canada Business Corporations Act (Inc., Corp.) and the provincial business corporations acts; Canada Not-for-profit Corporations Act';

  @override
  List<LegalFormEntry> get legalForms => const [
    LegalFormEntry(code: 'sole', abbreviation: 'Sole proprietorship', name: 'Sole proprietorship'),
    LegalFormEntry(code: 'inc', abbreviation: 'Inc.', name: 'Corporation', takesCapital: true),
    LegalFormEntry(code: 'partnership', abbreviation: 'Partnership', name: 'General partnership'),
    LegalFormEntry(code: 'npo', abbreviation: 'NPO', name: 'Not-for-profit corporation', association: true),
  ];

  @override
  List<String> mentions(InvoiceMentionContext context) => [
    // The two numbers are independent: the QST one needs its own number and
    // the tax charged, never the GST/HST one.
    if (context.sellerVatRegistered && context.sellerVatId.trim().isNotEmpty)
      'GST/HST No. \u00b7 N\u00b0 de TPS/TVH : '
          '${formatCanadianRegistration(context.sellerVatId)}',
    if (context.sellerVatRegistered &&
        context.qstCharged &&
        context.sellerLegalId.trim().isNotEmpty)
      'QST No. \u00b7 N\u00b0 de TVQ : '
          '${formatCanadianRegistration(context.sellerLegalId)}',
  ];
}
