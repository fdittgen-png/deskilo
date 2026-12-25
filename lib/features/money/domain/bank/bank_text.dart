// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a document's number is found in what a bank wrote. Pure Dart.

/// Whether [text] names the document [number] as a word of its own, whatever the case: a number inside a longer one
/// ("2026-00421" for "2026-0042") does not count. A number without a digit is no document number: it would be found in
/// any sentence.
bool bankWordsName(String text, String number) {
  final n = number.trim().toUpperCase();
  return n.contains(RegExp('[0-9]')) && namesWholeWord(text.toUpperCase(), n);
}

/// Whether [text] (upper case) holds [number] (upper case) with no letter and no digit beside it.
bool namesWholeWord(String text, String number) {
  bool alnum(int c) => (c >= 48 && c <= 57) || (c >= 65 && c <= 90);
  for (var at = text.indexOf(number); at >= 0; at = text.indexOf(number, at + 1)) {
    final end = at + number.length;
    final before = at == 0 || !alnum(text.codeUnitAt(at - 1));
    final after = end == text.length || !alnum(text.codeUnitAt(end));
    if (before && after) return true;
  }
  return false;
}
