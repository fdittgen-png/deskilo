// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- British invoice mentions: the law adds no line to an
// invoice beyond the Directive's list here, but declares the family of its
// payment-clause rules (the owner's own wording prints, nothing automatic).
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// Bumped in the same commit as any change of what this add-on states.
const gbInvoiceMentionsImplementationVersion = '2';

/// The British invoice mentions.
class GbInvoiceMentions extends InvoiceMentionsContribution {
  const GbInvoiceMentions();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'gb.invoice_mentions',
    implementationVersion: gbInvoiceMentionsImplementationVersion,
    contractVersion: invoiceMentionsContractVersion,
    formatVersion: 'clauses-no-mention',
    capabilityId: 'invoice_mentions.GB',
  );

  @override
  String get profileFamily => 'gb';

  @override
  String get legalFormsSource => 'Companies Act 2006 (Ltd, PLC), Limited Liability Partnerships Act 2000 (LLP); Companies House\'s guidance on company types';

  @override
  List<LegalFormEntry> get legalForms => const [
    LegalFormEntry(code: 'sole', abbreviation: 'Sole trader', name: 'Sole trader'),
    LegalFormEntry(code: 'ltd', abbreviation: 'Ltd', name: 'Private company limited by shares', takesCapital: true),
    LegalFormEntry(code: 'plc', abbreviation: 'PLC', name: 'Public limited company', takesCapital: true),
    LegalFormEntry(code: 'llp', abbreviation: 'LLP', name: 'Limited liability partnership'),
    LegalFormEntry(code: 'partnership', abbreviation: 'Partnership', name: 'General partnership'),
  ];

  @override
  List<String> mentions(InvoiceMentionContext context) => const [];
}
