// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A radio tag that carries a trade number: EPC SGTIN-96, the form most tagged goods come with. It is read back into the
// number of the barcode it stands for.

/// The bits of the company prefix with its digits, and of the item reference with its digits, by the tag's partition.
const _partitions = [
  (company: 40, companyDigits: 12, item: 4, itemDigits: 1),
  (company: 37, companyDigits: 11, item: 7, itemDigits: 2),
  (company: 34, companyDigits: 10, item: 10, itemDigits: 3),
  (company: 30, companyDigits: 9, item: 14, itemDigits: 4),
  (company: 27, companyDigits: 8, item: 17, itemDigits: 5),
  (company: 24, companyDigits: 7, item: 20, itemDigits: 6),
  (company: 20, companyDigits: 6, item: 24, itemDigits: 7),
];

/// The 14 digits of the trade number the tag [hex] carries; null when it is no SGTIN-96 tag.
String? gtinOfSgtin96(String hex) {
  if (!RegExp(r'^30[0-9A-F]{22}$').hasMatch(hex)) return null;
  final bits = BigInt.parse(hex, radix: 16);
  int at(int from, int length) => ((bits >> (96 - from - length)) & ((BigInt.one << length) - BigInt.one)).toInt();
  final partition = at(11, 3);
  if (partition >= _partitions.length) return null;
  final p = _partitions[partition];
  final company = '${at(14, p.company)}'.padLeft(p.companyDigits, '0');
  final item = '${at(14 + p.company, p.item)}'.padLeft(p.itemDigits, '0');
  if (company.length > p.companyDigits || item.length > p.itemDigits) return null;
  // the first digit of the item reference is the packaging level, which a trade number starts with
  final body = '${item[0]}$company${item.substring(1)}';
  var sum = 0;
  for (var i = 0; i < 13; i++) {
    sum += int.parse(body[i]) * (i.isEven ? 3 : 1);
  }
  return '$body${(10 - sum % 10) % 10}';
}
