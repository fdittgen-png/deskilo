// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- what Italian law adds to an invoice: the EUR 2 stamp
// duty on a document whose amount not subject to VAT exceeds EUR 77.47
// (D.P.R. 642/1972, tariff art. 13). Moved from the invoice model with the
// statutory text unchanged (a parity golden pins it).
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// Bumped in the same commit as any change of the lines this add-on states.
const itInvoiceMentionsImplementationVersion = '2';

/// The amount not subject to VAT above which the stamp duty is due, in euro
/// cents (EUR 77.47, D.P.R. 642/1972, tariff art. 13).
const _stampDutyThresholdCents = 7747;

/// The stamp duty line.
const _stampDutyMention =
    'Imposta di bollo da \u20ac 2,00 assolta ai sensi del D.P.R. 642/1972.';

/// The Italian invoice mentions.
class ItInvoiceMentions extends InvoiceMentionsContribution {
  const ItInvoiceMentions();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'it.invoice_mentions',
    implementationVersion: itInvoiceMentionsImplementationVersion,
    contractVersion: invoiceMentionsContractVersion,
    formatVersion: 'dpr-642-1972',
    capabilityId: 'invoice_mentions.IT',
  );

  @override
  String get legalFormsSource => 'Codice civile, libro V (S.r.l., S.r.l.s., S.p.A., S.n.c., S.a.s.) and the Registro delle imprese; Codice del Terzo settore for associations';

  @override
  List<LegalFormEntry> get legalForms => const [
    LegalFormEntry(code: 'ditta', abbreviation: 'Ditta individuale', name: 'Impresa individuale'),
    LegalFormEntry(code: 'srl', abbreviation: 'S.r.l.', name: 'Società a responsabilità limitata', takesCapital: true),
    LegalFormEntry(code: 'srls', abbreviation: 'S.r.l.s.', name: 'Società a responsabilità limitata semplificata', takesCapital: true),
    LegalFormEntry(code: 'spa', abbreviation: 'S.p.A.', name: 'Società per azioni', takesCapital: true),
    LegalFormEntry(code: 'snc', abbreviation: 'S.n.c.', name: 'Società in nome collettivo'),
    LegalFormEntry(code: 'sas', abbreviation: 'S.a.s.', name: 'Società in accomandita semplice'),
    LegalFormEntry(code: 'association', abbreviation: 'Associazione', name: 'Associazione senza scopo di lucro', association: true),
  ];

  @override
  List<String> mentions(InvoiceMentionContext context) => [
    // EUR only, and strictly above the threshold not subject to VAT.
    if (context.currency.toUpperCase() == 'EUR' &&
        context.untaxedMinor > _stampDutyThresholdCents)
      _stampDutyMention,
  ];
}
