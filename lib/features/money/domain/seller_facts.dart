// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sheet "What your invoices must state" asks: the facts of the business that a refused document names, and
// nothing else. The rules live here, without a widget, so the sheet only draws them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;

import 'invoice_missing.dart';

/// One fact of the business the sheet can ask.
enum SellerFact { address, vatAnswer, registration, vatNumber }

/// A field of the sheet, named the way its form knows it.
enum SellerFactField { street, postalCode, city, vatRegime, legalId, vatId }

/// Why a field stops the save.
enum SellerFactProblem { empty, unanswered, vatIdFormat }

/// What the business has stored, and what its country asks of a business that charges no VAT.
typedef SellerFactsHeld = ({
  VatRegime regime,

  /// Whether a person ever gave the answer about VAT; a new business holds one that nobody gave.
  bool answered,
  String vatId,
  String legalId,

  /// The country's law wants a number of a business without VAT: its registration number, or its VAT number.
  bool numberWithoutVat,
});

/// The facts the sheet shows, and those of them it does not save without.
typedef SellerFactsAsked = ({Set<SellerFact> shown, Set<SellerFact> required});

/// What the person typed, trimmed; the answer is null until one is chosen.
typedef SellerFactsDraft = ({
  String street,
  String postalCode,
  String city,
  VatRegime? regime,
  String legalId,
  String vatId,
});

/// The missing facts that a VAT number settles.
const _vatNumberKeys = {
  InvoiceMissing.sellerVatId,
  InvoiceMissing.sellerVatIdFormat,
  InvoiceMissing.sellerUidFormat,
  InvoiceMissing.sellerBnFormat,
};

/// Whether the sheet can settle at least one of the [missing] facts. A region, an unsupported country, a site or a
/// currency is none of its fields: those stay with the legal identity page.
bool sellerFactsCanAnswer(Iterable<String> missing) => missing
    .map(InvoiceMissing.fromWire)
    .any(
      (fact) =>
          fact == InvoiceMissing.sellerAddress ||
          fact == InvoiceMissing.sellerRegimeUnconfirmed ||
          fact == InvoiceMissing.sellerTaxNumber ||
          _vatNumberKeys.contains(fact),
    );

/// The answer the sheet starts with: the stored one, or none where the business still holds "outside VAT" and nobody
/// ever said so. Preselecting that one would turn a default into an answer.
VatRegime? sellerAnswerToStartWith(SellerFactsHeld held) =>
    !held.answered && held.regime == VatRegime.notSubject ? null : held.regime;

/// What the sheet asks for the [missing] facts while [answer] is the answer chosen in it.
///
/// Saving the identity also records that somebody answered the question about VAT. So the question is asked whenever
/// nobody has, even if the document named only the address: a save must not answer it in silence.
SellerFactsAsked sellerFactsAsked(Iterable<String> missing, {required SellerFactsHeld held, required VatRegime? answer}) {
  final facts = missing.map(InvoiceMissing.fromWire).toSet();
  final asksAnswer = !held.answered || facts.contains(InvoiceMissing.sellerRegimeUnconfirmed);
  // The numbers the document named were judged under the stored answer: they stand while that answer does.
  final sameAnswer = answer == held.regime;
  final vatNumber =
      (answer == VatRegime.vatRegistered && held.vatId.isEmpty) || (sameAnswer && facts.any(_vatNumberKeys.contains));
  final withoutNumber =
      asksAnswer &&
      answer != null &&
      answer != VatRegime.vatRegistered &&
      held.numberWithoutVat &&
      held.vatId.isEmpty &&
      held.legalId.isEmpty;
  final registration = withoutNumber || (sameAnswer && facts.contains(InvoiceMissing.sellerTaxNumber));
  final shown = {
    if (facts.contains(InvoiceMissing.sellerAddress)) SellerFact.address,
    if (asksAnswer) SellerFact.vatAnswer,
    if (registration) SellerFact.registration,
    if (vatNumber) SellerFact.vatNumber,
  };
  return (
    shown: shown,
    // An association may have no registration number at all, and its documents are complete without one.
    required: {...shown}..removeWhere((f) => f == SellerFact.registration && answer == VatRegime.notSubject),
  );
}

/// What stops [draft] from being saved, field by field in the order of the sheet; empty when nothing does.
/// [reference] holds the forms of the VAT numbers; without it only an empty number is refused.
Map<SellerFactField, SellerFactProblem> sellerFactsProblems(
  SellerFactsDraft draft, {
  required SellerFactsAsked asked,
  required TaxReferenceSet? reference,
}) {
  final required = asked.required;
  final address = required.contains(SellerFact.address);
  final vatNumber = required.contains(SellerFact.vatNumber);
  return {
    if (address && draft.street.isEmpty) SellerFactField.street: SellerFactProblem.empty,
    if (address && draft.postalCode.isEmpty) SellerFactField.postalCode: SellerFactProblem.empty,
    if (address && draft.city.isEmpty) SellerFactField.city: SellerFactProblem.empty,
    if (required.contains(SellerFact.vatAnswer) && draft.regime == null)
      SellerFactField.vatRegime: SellerFactProblem.unanswered,
    if (required.contains(SellerFact.registration) && draft.legalId.isEmpty)
      SellerFactField.legalId: SellerFactProblem.empty,
    if (vatNumber && draft.vatId.isEmpty)
      SellerFactField.vatId: SellerFactProblem.empty
    else if (vatNumber && reference != null && !looksLikeEuVatId(draft.vatId, reference: reference))
      SellerFactField.vatId: SellerFactProblem.vatIdFormat,
  };
}
