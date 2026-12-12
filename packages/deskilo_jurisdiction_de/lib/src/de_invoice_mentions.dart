// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- German invoice mentions: the law adds no line to an
// invoice beyond the Directive's list here, but declares the family of its
// payment-clause rules (the owner's own wording prints, nothing automatic).
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// Bumped in the same commit as any change of what this add-on states.
const deInvoiceMentionsImplementationVersion = '2';

/// The German invoice mentions.
class DeInvoiceMentions extends InvoiceMentionsContribution {
  const DeInvoiceMentions();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'de.invoice_mentions',
    implementationVersion: deInvoiceMentionsImplementationVersion,
    contractVersion: invoiceMentionsContractVersion,
    formatVersion: 'clauses-no-mention',
    capabilityId: 'invoice_mentions.DE',
  );

  @override
  String get profileFamily => 'de';

  @override
  String get legalFormsSource => 'Handelsgesetzbuch (e.K., OHG, KG), GmbH-Gesetz (GmbH, UG (haftungsbeschränkt)), Aktiengesetz (AG), Bürgerliches Gesetzbuch (GbR, e.V.)';

  @override
  String get registrationExample => 'Amtsgericht Charlottenburg, HRB 123456';

  @override
  List<LegalFormEntry> get legalForms => const [
    LegalFormEntry(code: 'ek', abbreviation: 'e.K.', name: 'Eingetragener Kaufmann'),
    LegalFormEntry(code: 'gmbh', abbreviation: 'GmbH', name: 'Gesellschaft mit beschränkter Haftung', takesCapital: true),
    LegalFormEntry(code: 'ug', abbreviation: 'UG (haftungsbeschränkt)', name: 'Unternehmergesellschaft (haftungsbeschränkt)', takesCapital: true),
    LegalFormEntry(code: 'ag', abbreviation: 'AG', name: 'Aktiengesellschaft'),
    LegalFormEntry(code: 'gbr', abbreviation: 'GbR', name: 'Gesellschaft bürgerlichen Rechts'),
    LegalFormEntry(code: 'ohg', abbreviation: 'OHG', name: 'Offene Handelsgesellschaft'),
    LegalFormEntry(code: 'kg', abbreviation: 'KG', name: 'Kommanditgesellschaft'),
    LegalFormEntry(code: 'ev', abbreviation: 'e.V.', name: 'Eingetragener Verein', association: true),
  ];

  @override
  List<String> mentions(InvoiceMentionContext context) => const [];
}
