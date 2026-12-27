// SPDX-License-Identifier: AGPL-3.0-or-later
import 'capability_descriptor.dart';
import 'legal_form.dart';

/// What an invoice bills, where a country's law asks the document to say it.
enum OperationCategory {
  /// Deliveries of goods only.
  goods,

  /// Supplies of services only.
  services,

  /// Goods and services.
  both,

  /// The lines of the invoice do not say it.
  unknown,
}

/// What a country's own law needs to know about an invoice to say what it adds
/// to it. Neutral: no invoice model, no tax reference, no clock.
class InvoiceMentionContext {
  const InvoiceMentionContext({
    required this.sellerVatRegistered,
    required this.currency,
    required this.untaxedMinor,
    required this.correction,
    this.rectifies = '',
    this.correctionReason = '',
    this.sellerVatId = '',
    this.sellerLegalId = '',
    this.qstCharged = false,
    this.operationCategory = OperationCategory.unknown,
  });

  /// Whether the seller charges VAT under the ordinary regime.
  final bool sellerVatRegistered;

  /// The document currency (ISO 4217, any case).
  final String currency;

  /// The gross of the supplies that carry no VAT other than a reverse charge,
  /// in minor units of [currency].
  final int untaxedMinor;

  /// A credit note or a replacement.
  final bool correction;

  /// The number of the document a correction rectifies; '' when none.
  final String rectifies;

  /// The correction reason code the document froze; '' when none.
  final String correctionReason;
  final String sellerVatId;
  final String sellerLegalId;

  /// Whether the Quebec sales tax is charged on the document.
  final bool qstCharged;

  /// Whether the document bills goods, services or both; an add-on states nothing where it is not known. Additive: the
  /// contract stays at version 1.
  final OperationCategory operationCategory;
}

/// One country's mentions: the lines its own law adds to an invoice beyond the
/// Directive's list, in the seller's language, exactly as printed. Pure: the
/// same context gives the same lines; it reads no clock, network or
/// repository. The country is the one in the capability id
/// (`invoice_mentions.IT`).
abstract class InvoiceMentionsContribution {
  const InvoiceMentionsContribution();

  CapabilityDescriptor get descriptor;

  /// The lines for [context], in print order; empty when the law adds none.
  List<String> mentions(InvoiceMentionContext context);

  /// The correction reason codes the country's law asks a correcting invoice
  /// to carry, in the order they are offered (Spain: R1-R5); empty when it
  /// asks none. Additive: the contract stays at version 1.
  List<String> get correctionReasonCodes => const [];

  /// The legal forms of the country a business is picked from, in the order they are offered; empty when the
  /// country lists none (the free text stays). Additive: the contract stays at version 1.
  List<LegalFormEntry> get legalForms => const [];

  /// Where [legalForms] comes from: the register or the law that names the forms. Required for a country
  /// that lists forms, so a wrong abbreviation (a legal mention) can be traced to its source.
  String get legalFormsSource => '';

  /// A trade register line as the country's businesses print it (`Amtsgericht Charlottenburg, HRB 123456`): the
  /// example under the legal identity's register field, a national term like [legalForms]; empty when the country
  /// gives none and the host's general example applies. Additive: the contract stays at version 1.
  String get registrationExample => '';

  /// The family of the payment-clause rules the country's law gives an
  /// invoice (`fr`, `de`, `gb`, `ch`, `ca`, `us`: the name the host's legal
  /// profile carries, followed by `Business` or `Consumer`); empty when the
  /// country has no family of its own and the host's fallback applies.
  /// Additive: the contract stays at version 1.
  String get profileFamily => '';

  /// The payment clauses a BUSINESS customer's invoice prints in the host's
  /// default wording when the owner wrote none, by clause id
  /// (`latePenalty`, `recoveryIndemnity`, `escompte`); empty when the law
  /// makes none automatic. The wording stays the host's, in the reader's
  /// language. Additive: the contract stays at version 1.
  Set<String> get automaticClauses => const {};

  /// The seller's VAT or tax registration number as the country prints it on
  /// an invoice (a Swiss UID as `CHE-123.456.789`, a Canadian business number
  /// as `123456789 RT0001`); [id] unchanged when it is not one the country
  /// knows how to format. Additive: the contract stays at version 1.
  String formatSellerVatId(String id) => id;

  /// Whether an e-invoice between two businesses of this country must name
  /// the buyer's legal id (France's SIREN, from the e-invoicing reform).
  /// Additive: the contract stays at version 1.
  bool get requiresDomesticBuyerLegalId => false;

  /// Whether an invoice of this country states if it bills goods, services or both, so that a line which does not say
  /// it by itself is asked. Additive: the contract stays at version 1.
  bool get statesGoodsOrServices => false;

  /// Whether the national CII profile writes the invoice's frozen payment
  /// clauses as CIUS notes. Additive: the contract stays at version 1.
  bool get writesNationalCiusNotes => false;

  /// The ISO 6523 scheme of a legal registration; empty when this country's
  /// rules do not identify it. Additive: the contract stays at version 1.
  String legalIdScheme(String legalId) => '';

  /// The VATEX code a seller of this country names for a VAT exemption of
  /// category E, where the code list has a national one; '' when it has none.
  /// Additive: the contract stays at version 1.
  String get exemptionReasonCode => '';

  /// The words the country's law prescribes on an invoice whose customer owes the VAT, exactly as an official text gives them;
  /// empty when no such text is at hand, and then the tax reference answers. Additive: the contract stays at version 1.
  String get reverseChargeWords => '';

  /// The seller's second registration number (the Quebec sales tax number)
  /// as the country prints it; [id] unchanged when it is not one. Additive.
  String formatSellerLegalId(String id) => id;
}
