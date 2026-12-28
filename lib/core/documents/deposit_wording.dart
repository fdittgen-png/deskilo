// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words an appointment's deposit is named by on its document, as the server writes them (deposit_document_label,
// 1237): the business's language chooses the words, its country whether the deposit is arrhes. France says Arrhes;
// elsewhere each language keeps its ordinary word for a deposit. The remainder invoice of an appointment that took
// place names its deposit invoice in the same language (remainder_line_label, 1196), and the cancellation indemnity
// kept in place of a deposit is worded and exempted as the server words it (indemnity_line_label, indemnity_vat_reason).

/// The deposit word of each language, by its two-letter code; English is the fallback.
const _ordinary = {'fr': 'Acompte : ', 'de': 'Anzahlung: ', 'es': 'Anticipo: ', 'it': 'Acconto: '};

/// The arrhes word of each language: a sum the person loses on cancelling and the business returns twice.
const _arrhes = {'fr': 'Arrhes : ', 'de': 'Anzahlung (Arrhes): ', 'es': 'Arras: ', 'it': 'Caparra: '};

/// The deposit invoice line for [service] in [language] (a locale such as `fr` or `fr_FR`; English when empty or
/// unknown): "Arrhes : Massage" where [arrhes] (the country's catalogue says so), "Acompte : Massage" otherwise. Used by
/// the Demo, which issues its deposits itself, so that its documents read as the server's do.
String depositLineLabel(String service, {required String language, required bool arrhes}) {
  final code = language.trim().toLowerCase();
  final key = code.length < 2 ? 'en' : code.substring(0, 2);
  final words = arrhes ? _arrhes : _ordinary;
  return '${words[key] ?? (arrhes ? 'Deposit (arrhes): ' : 'Deposit: ')}${service.trim()}';
}

/// The remainder line of each language, the service then the deposit invoice's number, as the server writes it
/// (remainder_line_label); English is the fallback.
const _remainder = {
  'fr': ('Solde : ', ' (acompte facturé n° '),
  'de': ('Restbetrag: ', ' (Anzahlungsrechnung Nr. '),
  'es': ('Saldo: ', ' (factura de anticipo n.º '),
  'it': ('Saldo: ', ' (fattura di acconto n. '),
};

/// The line of the invoice that bills what is left of [service]'s price once its deposit, invoiced as [number], is
/// applied, in [language] (as [depositLineLabel] reads it): "Solde : Massage (acompte facturé n° F-0042)". Used by the
/// Demo, which issues the remainder itself, so that the invoice names its deposit invoice as the server's does.
String remainderLineLabel(String service, String number, {required String language}) {
  final code = language.trim().toLowerCase();
  final (head, middle) =
      _remainder[code.length < 2 ? 'en' : code.substring(0, 2)] ?? ('Balance: ', ' (deposit invoice no. ');
  return '$head${service.trim()}$middle${number.trim()})';
}

/// What a deposit on a quote is called after the deposit word, before the quote's number, as the server writes it
/// (quote_deposit_subject); English is the fallback.
const _quoteWord = {'fr': 'devis ', 'de': 'Angebot ', 'es': 'presupuesto ', 'it': 'preventivo '};

/// The subject of the deposit asked on the quote [reference] in [language] (as [depositLineLabel] reads it), with the
/// share when a share was asked: "devis DEV-2026-0001 (30 %)". Used by the Demo, which issues its deposits itself.
String quoteDepositSubject(String reference, {required String language, num? percent}) =>
    _subject(_quoteWord, 'quote ', reference, language: language, percent: percent);

/// The word for an order before its number, as the server writes it (order_deposit_draft_lines); English is the fallback.
const _orderWord = {'fr': 'commande ', 'de': 'Auftrag ', 'es': 'pedido ', 'it': 'ordine '};

/// The subject of a deposit on the order [reference] in [language], as [quoteDepositSubject] says the one of a quote.
String orderDepositSubject(String reference, {required String language, num? percent}) =>
    _subject(_orderWord, 'order ', reference, language: language, percent: percent);

/// [reference] after its word in [language] out of [words], or after [english], with the share when one was asked.
String _subject(
  Map<String, String> words,
  String english,
  String reference, {
  required String language,
  num? percent,
}) {
  final key = _keyOf(language);
  final head = '${words[key] ?? english}$reference';
  if (percent == null) return head;
  final share = percent == percent.roundToDouble()
      ? percent.round().toString()
      : percent.toString();
  return '$head (${words.containsKey(key) ? share.replaceFirst('.', ',') : share} %)';
}

/// The line that takes a deposit invoice off a final invoice, before its number, as the server writes it
/// (deposit_deduction_label): the ordinary word and the arrhes word of each language; English is the fallback.
const _deduction = {
  'fr': ("Moins facture d'acompte n° ", "Moins facture d'arrhes n° "),
  'de': ('Abzüglich Anzahlungsrechnung Nr. ', 'Abzüglich Arrhes-Rechnung Nr. '),
  'es': ('Menos factura de anticipo n.º ', 'Menos factura de arras n.º '),
  'it': ('Meno fattura di acconto n. ', 'Meno fattura di caparra n. '),
};

/// The line of a final invoice that takes the deposit invoice [number] off, in [language]: "Moins facture d'acompte n°
/// F-0042", with the arrhes word where [arrhes]. Used by the Demo, which issues its final invoices itself.
String depositDeductionLabel(String number, {required String language, required bool arrhes}) {
  final (ordinary, consumer) =
      _deduction[_keyOf(language)] ?? ('Less deposit invoice no. ', 'Less arrhes invoice no. ');
  return '${arrhes ? consumer : ordinary}$number';
}

/// The indemnity line of each language, before the service, as the server writes it (indemnity_line_label); English
/// is the fallback.
const _indemnity = {
  'fr': "Indemnité d'annulation : ",
  'de': 'Stornoentschädigung: ',
  'es': 'Indemnización por cancelación: ',
  'it': 'Indennizzo di cancellazione: ',
};

/// The reason an indemnity carries no VAT, in each language, as the server writes it (indemnity_vat_reason); English
/// is the fallback.
const _outsideVat = {
  'fr': "Hors champ d'application de la TVA",
  'de': 'Nicht steuerbar (außerhalb des Anwendungsbereichs der Umsatzsteuer)',
  'es': 'No sujeto al IVA',
  'it': 'Fuori campo IVA',
};

/// The two-letter key of [language] the tables above are read by: `en` when it is empty.
String _keyOf(String language) {
  final code = language.trim().toLowerCase();
  return code.length < 2 ? 'en' : code.substring(0, 2);
}

/// The line of the cancellation indemnity a business keeps in place of [service]'s deposit, in [language] (as
/// [depositLineLabel] reads it): "Indemnité d'annulation : Massage". Used by the Demo, which issues the indemnity
/// itself, so that its document reads as the server's does.
String indemnityLineLabel(String service, {required String language}) =>
    '${_indemnity[_keyOf(language)] ?? 'Cancellation indemnity: '}${service.trim()}';

/// Why the cancellation indemnity carries no VAT, in [language]: an indemnity for a service not performed pays for no
/// supply, so it is outside the scope of VAT ("Hors champ d'application de la TVA").
String indemnityVatReason({required String language}) =>
    _outsideVat[_keyOf(language)] ?? 'Outside the scope of VAT';
