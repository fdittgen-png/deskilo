// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3429 (of #3328) -- what French law adds to an invoice: the category of the
// operation (CGI ann. II art. 242 nonies A, since the 2026 e-invoicing reform).
// The invoice states whether it bills deliveries of goods, supplies of services or
// both (Service-Public, F31808: the information and its terms, no fixed
// sentence); where its lines do not say it, nothing is stated.
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';

/// Bumped in the same commit as any change of the lines this add-on states.
const frInvoiceMentionsImplementationVersion = '3';

/// The French invoice mentions.
class FrInvoiceMentions extends InvoiceMentionsContribution {
  const FrInvoiceMentions();

  @override
  CapabilityDescriptor get descriptor => const CapabilityDescriptor(
    moduleId: 'fr.invoice_mentions',
    implementationVersion: frInvoiceMentionsImplementationVersion,
    contractVersion: invoiceMentionsContractVersion,
    formatVersion: 'cgi-242-nonies-a',
    capabilityId: 'invoice_mentions.FR',
  );

  /// Art. L441-9 / L441-10 code de commerce: between professionals the late
  /// penalties, the fixed recovery indemnity (art. D441-5) and the discount
  /// conditions are mandatory mentions.
  @override
  String get profileFamily => 'fr';

  @override
  bool get requiresDomesticBuyerLegalId => true;

  @override
  bool get statesGoodsOrServices => true;

  @override
  bool get writesNationalCiusNotes => true;

  /// SIREN (nine digits) and SIRET (fourteen digits); any other identifier
  /// stays plain text. Moved from the CII writer without changing the rule.
  @override
  String legalIdScheme(String legalId) {
    final compact = legalId.replaceAll(' ', '');
    final digits = compact.replaceAll(RegExp('[^0-9]'), '');
    if (digits != compact) return '';
    if (digits.length == 9) return '0002';
    if (digits.length == 14) return '0009';
    return '';
  }

  @override
  String get exemptionReasonCode => 'VATEX-FR-FRANCHISE';

  @override
  Set<String> get automaticClauses => const {
    'latePenalty',
    'recoveryIndemnity',
    'escompte',
  };

  @override
  String get legalFormsSource => 'Service-Public.fr « Choisir une forme juridique » and INSEE\'s catégories juridiques des entreprises (nomenclature of legal categories); the association under the loi du 1er juillet 1901';

  @override
  String get registrationExample => 'RCS Saint-Brieuc 680 357 910';

  @override
  List<LegalFormEntry> get legalForms => const [
    LegalFormEntry(code: 'ei', abbreviation: 'EI', name: 'Entreprise individuelle'),
    LegalFormEntry(code: 'eurl', abbreviation: 'EURL', name: 'Entreprise unipersonnelle à responsabilité limitée', takesCapital: true),
    LegalFormEntry(code: 'sarl', abbreviation: 'SARL', name: 'Société à responsabilité limitée', takesCapital: true),
    LegalFormEntry(code: 'sas', abbreviation: 'SAS', name: 'Société par actions simplifiée', takesCapital: true),
    LegalFormEntry(code: 'sasu', abbreviation: 'SASU', name: 'Société par actions simplifiée unipersonnelle', takesCapital: true),
    LegalFormEntry(code: 'sa', abbreviation: 'SA', name: 'Société anonyme', takesCapital: true),
    LegalFormEntry(code: 'snc', abbreviation: 'SNC', name: 'Société en nom collectif', takesCapital: true),
    LegalFormEntry(code: 'sci', abbreviation: 'SCI', name: 'Société civile immobilière', takesCapital: true),
    LegalFormEntry(code: 'association', abbreviation: 'Association loi 1901', name: 'Association déclarée (loi du 1er juillet 1901)', association: true),
  ];

  @override
  List<String> mentions(InvoiceMentionContext context) => [
    if (context.sellerVatRegistered) ?_categoryLine(context.operationCategory),
  ];
}

/// The line that states [category]; null where it is not known.
String? _categoryLine(OperationCategory category) => switch (category) {
  OperationCategory.goods => "Catégorie de l'opération : livraison de biens.",
  OperationCategory.services => "Catégorie de l'opération : prestation de services.",
  OperationCategory.both => "Catégorie de l'opération : livraison de biens et prestation de services.",
  OperationCategory.unknown => null,
};
