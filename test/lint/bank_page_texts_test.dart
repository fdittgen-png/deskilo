// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The pages of the bank take the texts of a movement from one place, BankMovementWords, and the movements from the
// providers that hide them while the app is being filmed. A page that reads a text of a movement itself, or asks the
// repository for the lines, is named here.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _pages = 'lib/features/money/presentation';

/// The texts only a movement of the bank has.
final _movementText = RegExp(r'\.(counterpartyName|counterpartyIban|remittance|endToEndId|transactionId)\b');

/// The reference of a movement; other records of the money have one too, so it is told by the variable's name.
final _movementReference = RegExp(r'\b(line|item\.line|l\.line|movement)[?!]?\.reference\b');

/// A page that asks the server for movements instead of a provider.
final _rawLines = RegExp(r'\.(fetchLines|fetchPurchaseLines)\(');

/// Whether the file at [path] is a page of the bank, or of a purchase's bank lines.
bool _isBankPage(String path) => path.split('/').last.contains('bank_');

/// Each line of [source], a file at [path], that reads a text of a movement past the one place.
List<String> directReads(String path, String source) => [
  for (final (i, line) in source.split('\n').indexed)
    if (!line.trimLeft().startsWith('//') &&
        [_movementText, _movementReference, _rawLines].any((p) => p.hasMatch(line)))
      '$path:${i + 1}: ${line.trim()}',
];

void main() {
  test('no page of the bank reads a text of a movement itself', () {
    final pages = [
      for (final f in Directory(_pages).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') && _isBankPage(f.path)) f,
    ];
    expect(pages.length, greaterThan(8), reason: 'the pages are found');
    expect(
      [for (final f in pages) ...directReads(f.path, f.readAsStringSync())],
      isEmpty,
      reason: 'take the text from BankMovementWords in recorded_bank_lines.dart, which is covered while filming',
    );
  });

  test('a page that reads one is found, and one that asks the one place is not', () {
    const reads = [
      'Text(line.counterpartyName)',
      'Text(item.line.remittance)',
      'tooltip: l.counterpartyIban,',
      'Text(line.reference)',
      'final all = await repository.fetchLines(id);',
    ];
    for (final source in reads) {
      expect(directReads('bank_new_page.dart', 'Widget a() =>\n  $source'), hasLength(1), reason: source);
    }
    const asks = '// line.counterpartyName is not read here\nText(BankMovementWords.of(line).join())\nText(bill.reference)';
    expect(directReads('bank_new_page.dart', asks), isEmpty);
  });
}
