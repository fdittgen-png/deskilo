// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A statement says whose it is and of which days, and the file of every paper a
// customer receives is named after the paper, the customer and the day, in the
// language of the business and in plain letters.
import 'package:deskilo/core/files/file_names.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';

/// [text] without blanks and capitals: a PDF breaks a line where it has to.
String _bare(String text) => text.replaceAll(RegExp(r'\s+'), '').toLowerCase();

void main() {
  for (final (kind, said, name) in [
    ('customer_statement', ['Relevé de compte', 'Atelier Lumi', '3 rue des Arts', '34120', 'Pezenas', 'F-2026-1', '60,00 €'], r'^releve-de-compte-atelier-lumi-\d{4}-\d\d-\d\d\.pdf$'),
    ('customer_statement_period', ['Relevé sur une période', 'Atelier Lumi', '3 rue des Arts', '34120', '1 sept. 2026', '30 nov. 2026'], r'^releve-sur-une-periode-atelier-lumi-\d{4}-\d\d-\d\d\.pdf$'),
    ('quote', ['Devis'], r'^devis-.+-2026-11-16\.pdf$'),
    ('order', ['Tablier en lin'], r'^confirmation-de-commande-.+-\d{4}-\d\d-\d\d\.pdf$'),
    ('delivery_note', ['Atelier Lumi'], r'^bon-de-livraison-.*bc-0001-atelier-lumi-2026-11-20\.pdf$'),
  ]) {
    testWidgets('the $kind names its customer, on the paper and in the name of its file', (tester) async {
      final shared = await openBusinessLetter(tester, kind);
      final paper = _bare(await shareBusinessLetter(tester, kind, shared));
      for (final text in said) {
        expect(paper, contains(_bare(text)), reason: text);
      }
      expect(paper, isNot(contains('()')));
      expect(shared.single.name, matches(name));
    });
  }

  test('an accented letter becomes its plain one, and no mark of a path stays', () {
    expect(paperFileName('Relevé de compte', customer: 'Zoé & Fils / Œuvre', day: DateTime(2027, 1, 4)),
        'releve-de-compte-zoe-fils-oeuvre-2027-01-04.pdf');
    expect(paperFileName('Avoir A-2027-3', day: DateTime(2027, 1, 4)), 'avoir-a-2027-3-2027-01-04.pdf');
  });
}
