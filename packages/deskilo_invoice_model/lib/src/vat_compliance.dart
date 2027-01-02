// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #878 — the VAT rules the review pinned down as code: the mention a
// member state expects on an exempt or out-of-scope invoice when the
// owner wrote none, and the shape a European VAT identifier has to
// have before an e-invoice names it (a syntactic check; a VIES lookup
// is #895). Reviewed against Council Directive 2006/112/EC (art. 226,
// 289 CGI for France, § 19 UStG for Germany) and EN 16931 BR-E-10.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:meta/meta.dart';

import 'flat_rate_regime.dart';
import 'goods_free_of_vat.dart';
import 'invoice.dart';
import 'national_invoice_rules.dart';
import 'place_of_supply.dart' show uncl5305ReverseCharge;
import 'vat_goods_tax_point.dart';
import 'vat_regime.dart';

// #3333: the Canadian registration numbers live in the standards package, one
// copy for the application and the Canadian add-on.
export 'package:deskilo_jurisdiction_standards/deskilo_jurisdiction_standards.dart'
    show
        formatCanadianRegistration,
        formatSwissUid,
        isValidCanadianBn,
        isValidQstNumber,
        isValidSwissUid;

// #2354 — the EU set and the place-of-supply rule live in core/vat (pure,
// shared with the member screens); money code keeps importing them here.
export 'place_of_supply.dart';

/// The key of the legal snapshot that holds the day whose notes a credit note prints.
const notesDayKey = 'notes_on';

/// The day whose statutory notes [invoice] prints: its own, and for a credit note the day of the invoice it credits, so it
/// names no law that invoice did not name. A credit note that froze no such day has its own.
String notesDayOf(Invoice invoice) => switch (invoice.legalClauses?.notesOn) {
  final day? when day.isNotEmpty => day,
  _ => isoDay(invoice.issuedAt),
};

/// The statutory mention for a seller that charges no VAT, per country,
/// used when the owner left the exemption reason empty (BT-120 must
/// not be blank on a category E invoice, BR-E-10).
///
/// #2478 — the texts are rows of the tax reference store (`exemption_text`,
/// a country's own row or the shared `*` one); [asOf] names the day of the
/// document, so a text changed later never reaches an issued one.
///
/// #2356 — an exempt seller using the small-enterprise scheme of ANOTHER
/// member state (Directive 2020/285, since 2025) prints the identification
/// number with the `EX` suffix that state gave it, and says which scheme
/// (the `exempt_ex` text, whose `{vat_id}` is the number).
///
/// [flatRate] is the flat-rate regime the seller says it is under; where its country has that one, its note is printed.
String defaultExemptionMention(
  String countryCode,
  VatRegime regime, {
  String vatId = '',
  String flatRate = '',
  String? asOf,
  required TaxReferenceSet reference,
}) {
  final set = reference;
  if (regime == VatRegime.exempt && _isExNumber(vatId)) {
    return (set.mentionFor('exempt_ex', countryCode, asOf: asOf) ?? '')
        .replaceAll('{vat_id}', vatId.trim());
  }
  final chosen = flatRateNote(flatRate, countryCode, asOf: asOf, reference: set);
  if (chosen != null && regime != VatRegime.vatRegistered) return chosen;
  return switch (regime) {
    VatRegime.vatRegistered => '',
    VatRegime.exempt => set.mentionFor('exempt', countryCode, asOf: asOf) ?? '',
    VatRegime.notSubject =>
      set.mentionFor('not_subject', countryCode, asOf: asOf) ?? '',
  };
}

/// The sentence [countryCode] has for an [association] outside the scope of VAT (`not_subject_association`) on the day
/// [asOf]; null for any other seller, for one under a flat-rate regime [flatRate] of the country, and where the country has
/// none, so that the caller goes on to [defaultExemptionMention].
String? associationMention(
  String countryCode,
  VatRegime regime, {
  required bool association,
  String flatRate = '',
  String? asOf,
  required TaxReferenceSet reference,
}) =>
    association &&
        regime == VatRegime.notSubject &&
        flatRateNote(flatRate, countryCode, asOf: asOf, reference: reference) == null
    ? reference.ownMentionFor('not_subject_association', countryCode, asOf: asOf)
    : null;

/// #2356 — whether [vatId] is an identification number of the EU
/// small-enterprise scheme (the `EX` suffix).
bool _isExNumber(String vatId) {
  final id = vatId.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), '');
  return id.length > 6 && id.endsWith('EX');
}

/// Whether [vatId] has the shape its member state prescribes (the
/// VIES syntax, spaces and punctuation ignored). A prefix the table
/// does not know is NOT flagged — the check exists to catch typos in
/// the countries an e-invoice will actually meet, not to refuse the
/// world. An empty id is not a VAT id at all and returns false.
bool looksLikeEuVatId(String vatId, {String? asOf, required TaxReferenceSet reference}) {
  var id = vatId.toUpperCase().replaceAll(RegExp(r'[\s.\-]'), '');
  // #2356 — the EU small-enterprise scheme's number is the national one
  // with an `EX` suffix (art. 284(3) of the Directive).
  if (_isExNumber(id)) id = id.substring(0, id.length - 2);
  if (id.length < 4) return false;
  final prefix = id.substring(0, 2);
  final body = id.substring(2);
  final pattern = reference.vatIdBody(prefix, asOf: asOf);
  if (pattern == null) return true;
  return RegExp('^(?:$pattern)\$').hasMatch(body);
}

/// A statutory note, the languages of the country it is written in, and whether the country has these words of its own: the text
/// every other country shares is English.
typedef StatutoryNote = ({String text, List<String> languages, bool own});

/// The note [regime] of a seller in [country]: its row of the tax reference, else the [prescribed] words of its add-on, else the
/// shared text.
StatutoryNote statutoryNote(
  String regime,
  String country, {
  String prescribed = '',
  String? asOf,
  required TaxReferenceSet reference,
}) {
  final own = reference.ownMentionFor(regime, country, asOf: asOf) ?? prescribed;
  return own.isEmpty
      ? (text: reference.mentionFor(regime, country, asOf: asOf) ?? '', languages: const ['en'], own: false)
      : (text: own, languages: reference.documentLanguagesOf(country, asOf: asOf)?.languages ?? const [], own: true);
}

/// The note a document of a seller in [sellerCountry] carries (BT-120) where the customer owes the VAT: the customer reads it as
/// the reason no tax is charged. [rules] knows the words the law of a country prescribes.
StatutoryNote reverseChargeNote(
  String sellerCountry, {
  String? asOf,
  required TaxReferenceSet reference,
  required NationalInvoiceRules rules,
}) => statutoryNote(
  'reverse_charge',
  sellerCountry,
  prescribed: rules.reverseChargeWordsOf(sellerCountry),
  asOf: asOf,
  reference: reference,
);

/// The text of [reverseChargeNote].
@visibleForTesting
String reverseChargeMention(
  String sellerCountry, {
  String? asOf,
  required TaxReferenceSet reference,
  required NationalInvoiceRules rules,
}) => reverseChargeNote(sellerCountry, asOf: asOf, reference: reference, rules: rules).text;

/// The VATEX code for a category, when the code lists have one.
String exemptionCodeForCategory(
  String category,
  String sellerCountry,
  VatRegime regime,
  NationalInvoiceRules rules,
) =>
    switch (category) {
      uncl5305ReverseCharge => 'VATEX-EU-AE',
      // #985 — outside the EU.
      'G' => 'VATEX-EU-G',
      uncl5305UnionGoods => vatexUnionGoods,
      _ => regime.exemptionReasonCode(sellerCountry, rules: rules),
    };

/// #985 — the mention a supply outside the EU prints. #2354: only a
/// general service to a business established outside the EU is one
/// (art. 44) — never a desk, which is supplied where the building stands.
@visibleForTesting
String exportMention(String sellerCountry,
        {String? asOf, required TaxReferenceSet reference}) =>
    reference
        .mentionFor('export', sellerCountry, asOf: asOf) ??
    '';

/// #985 — the exemption text a document prints for [category], [reasons] being what the seller and the buyer state themselves: the
/// statutory mention for AE and G, the buyer's own reason for an exempt
/// buyer of a VAT-charging seller, the seller's text otherwise.
String exemptionMentionFor({
  required String category,
  required String sellerCountry,
  required ({String seller, String buyer}) reasons,
  required VatRegime regime,
  required TaxReferenceSet reference,
  required NationalInvoiceRules rules,
}) =>
    switch (category) {
      uncl5305ReverseCharge => reverseChargeMention(sellerCountry, reference: reference, rules: rules),
      'G' => exportMention(sellerCountry, reference: reference),
      'E' when regime == VatRegime.vatRegistered &&
              reasons.buyer.trim().isNotEmpty =>
        reasons.buyer.trim(),
      _ => reasons.seller,
    };

/// #896 — the mention a seller must print about WHEN its tax falls due.
/// France REQUIRES one when the seller opted for the debits, in the
/// words of CGI art. 242 nonies A, I-13° (« Option pour le paiement de
/// la taxe d'après les débits », #2355); on receipts — the legal rule for
/// services — it says so. Elsewhere it is said once, plainly, and harms
/// nothing; Italy's per cassa and Spain's criterio de caja mentions are
/// statutory too. [onPaymentBasis] is whether the tax waits for the
/// money (`VatTaxPointBasis.onReceipts`). Empty for a seller that
/// charges no VAT — there is no tax to be due.
///
/// Where the document dates its goods apart, [apart] is its lines and the
/// sentence is about its services: of goods and services it says so in the
/// words of `exigibility_receipts_services`, of goods alone nothing. A country
/// without such words has the sentence of its regime: a missing one would hide
/// that the services wait. A deposit
/// that is asked counts as a service here, because its tax waits for the money.
String exigibilityMention({
  required VatRegime regime,
  required String sellerCountry,
  required bool onPaymentBasis,
  Iterable<InvoiceLine> apart = const [],
  String? asOf,
  required TaxReferenceSet reference,
}) {
  if (regime != VatRegime.vatRegistered) return '';
  final goods = onPaymentBasis && apart.any((l) => l.dueAtDelivery);
  if (goods && !apart.any(_waitsForMoney)) return '';
  String? words(String key) => reference.mentionFor(key, sellerCountry, asOf: asOf);
  return (goods ? words('exigibility_receipts_services') : null) ??
      words(onPaymentBasis ? 'exigibility_receipts' : 'exigibility_invoices') ??
      '';
}

/// Whether [line] is a supply whose tax waits for the money where goods are
/// dated apart. Money netted on the invoice is no supply.
bool _waitsForMoney(InvoiceLine line) => !line.dueAtDelivery && line.kind != 'payment' && line.kind != 'expense';
