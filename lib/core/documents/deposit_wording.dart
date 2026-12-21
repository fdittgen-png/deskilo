// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words an appointment's deposit is named by on its document, as the server writes them (deposit_document_label,
// 1237): the business's language chooses the words, its country whether the deposit is arrhes. France says Arrhes;
// elsewhere each language keeps its ordinary word for a deposit. The remainder invoice of an appointment that took
// place names its deposit invoice in the same language (remainder_line_label, 1196).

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
