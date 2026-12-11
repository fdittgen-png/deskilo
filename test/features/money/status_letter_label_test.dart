// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The workspace status report's net figure is a net, never a "Balance due":
// the status letter names it with its own word.
import 'package:deskilo/features/money/domain/report_letter_layouts.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the status letter names status_net "Net", not "Balance due"', () {
    final xml = defaultLetterLayoutXml('status', const LetterStrings());
    expect(xml, contains('<cell>Net</cell><cell>{{ status_net }}</cell>'));
    expect(xml, isNot(contains('Balance due')));
  });

  test('a business word for it reaches the letter', () {
    final xml = defaultLetterLayoutXml(
      'status',
      const LetterStrings(statusNet: 'Solde net', balance: 'Reste à payer'),
    );
    expect(
      xml,
      contains('<cell>Solde net</cell><cell>{{ status_net }}</cell>'),
    );
    expect(xml, isNot(contains('Reste à payer')));
  });
}
