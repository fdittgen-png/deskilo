// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words an appointment's deposit is named by on its document, as the server writes them (deposit_document_label,
// 1237): the business's language chooses the words, its country whether the deposit is arrhes. France says Arrhes;
// elsewhere each language keeps its ordinary word for a deposit.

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
