// SPDX-License-Identifier: AGPL-3.0-or-later

/// The order of document numbers: the order in which their series issued them.
///
/// Digits count by their value and everything else letter by letter, so 10000 comes after 9999 and 2027-0001 after
/// 2026-10000. As texts, 10000 would come before 9999. The same order as `document_number_key` of the database.
int compareDocumentNumbers(String a, String b) {
  var i = 0, j = 0;
  while (i < a.length && j < b.length) {
    if (!_isDigit(a, i) || !_isDigit(b, j)) {
      final letter = a.codeUnitAt(i).compareTo(b.codeUnitAt(j));
      if (letter != 0) return letter;
      i++;
      j++;
      continue;
    }
    i = _pastZeros(a, i);
    j = _pastZeros(b, j);
    final endA = _pastDigits(a, i), endB = _pastDigits(b, j);
    // without leading zeros, the longer number is the greater one
    final longer = (endA - i).compareTo(endB - j);
    if (longer != 0) return longer;
    for (; i < endA; i++, j++) {
      final digit = a.codeUnitAt(i).compareTo(b.codeUnitAt(j));
      if (digit != 0) return digit;
    }
  }
  final rest = (a.length - i).compareTo(b.length - j);
  // 7 and 007 have one value: their texts keep the order total
  return rest != 0 ? rest : a.compareTo(b);
}

bool _isDigit(String s, int i) => s.codeUnitAt(i) ^ 0x30 <= 9;

int _pastDigits(String s, int i) {
  while (i < s.length && _isDigit(s, i)) {
    i++;
  }
  return i;
}

/// The first digit of the run at [i] that is not a leading zero; the last digit of a run of zeros.
int _pastZeros(String s, int i) {
  while (s.codeUnitAt(i) == 0x30 && i + 1 < s.length && _isDigit(s, i + 1)) {
    i++;
  }
  return i;
}

/// A document number as the key of a sorted column: see [compareDocumentNumbers].
class DocumentNumber implements Comparable<DocumentNumber> {
  const DocumentNumber(this.text);

  final String text;

  @override
  int compareTo(DocumentNumber other) => compareDocumentNumbers(text, other.text);
}
