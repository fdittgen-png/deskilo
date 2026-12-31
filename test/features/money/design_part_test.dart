// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts a save of the designs is made of: the app and the database name the same ones, keep them in the same place, and
// call the same two versions of them equal.
import 'dart:io';

import 'package:deskilo/core/failure/saved_as_seen.dart';
import 'package:deskilo/features/money/domain/address_window.dart';
import 'package:deskilo/features/money/domain/design_part.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the database says about one function, in the statement written from it.
String _function(String name) => File('supabase/schema/functions/$name.sql').readAsStringSync();

/// The place the database keeps [document] in, read from its own statement.
String? _placeInDatabase(String document) {
  final rule = RegExp(r"when p_document (=|~) '([^']*)' then (?:'(\w+)'|null)");
  for (final when in rule.allMatches(_function('document_design_place'))) {
    final hit = when[1] == '=' ? document == when[2] : RegExp(when[2]!).hasMatch(document);
    if (hit) return when[3];
  }
  return null;
}

/// The place the app keeps [document] in: the key of the stored designs that says something once its header does.
String _placeInApp(String document) {
  final stored = DesignPart.document('', document).put(InvoicePdfTemplate.empty, {'header': 'X'}).toJson();
  final without = InvoicePdfTemplate.empty.toJson();
  final key = stored.keys.firstWhere((key) => '${stored[key]}' != '${without[key]}');
  return key == 'header' ? 'root' : key;
}

void main() {
  final documents = [
    for (final kind in reportKinds(reminderLevels: kMaxReminderLevels)) kind.id,
  ];

  test('every document of the app has the same place in the database', () {
    expect(documents, containsAll(['invoice', 'proforma', 'statement', 'r1', 'quote']));
    expect({for (final id in documents) id: _placeInDatabase(id)}, {for (final id in documents) id: _placeInApp(id)});
  });

  test('every part the app names is one the database reads, and comes back as itself', () {
    final design = RegExp(RegExp(r"regexp_match\(p_part, '([^']+)'\)").firstMatch(_function('document_design_part'))![1]!);
    final language = RegExp(RegExp(r"m\[2\] !~ '([^']+)'").firstMatch(_function('document_design_part'))![1]!);
    expect(_function('document_design_part'), contains("p_part = '${const DesignPart.addressWindow().id}'"));
    for (final part in [
      for (final lang in ['', 'fr', 'de'])
        for (final id in documents) DesignPart.document(lang, id),
      const DesignPart.text('', 'greeting'),
      const DesignPart.text('it', 'a key: with a colon'),
    ]) {
      final read = design.firstMatch(part.id)!;
      expect((read[2], read[3]), (part.lang, part.name));
      expect(language.hasMatch(read[2]!), isTrue);
      expect(DesignPart.fromId(part.id), part);
    }
    expect(DesignPart.fromId('design::nothing_known'), isNull);
    expect(DesignPart.fromId('something'), isNull);
  });

  test('the words of a document that are compared are the ones the database compares', () {
    final plain = _function('document_design_plain');
    for (final word in ['header', 'body', 'footer', 'continuation', 'layout']) {
      expect(plain, contains("'$word'"));
      expect(DesignPart.compared({word: 'X'}), isNot(DesignPart.compared(null)));
    }
    expect(DesignPart.compared({'header': ''}), DesignPart.compared(null));
    expect(DesignPart.compared({'body': 'B', 'header': 'H'}), DesignPart.compared({'header': 'H', 'body': 'B'}));
  });

  test('a part is put into the designs without touching the rest', () {
    const designs = InvoicePdfTemplate(header: 'H', texts: {'a': '1', 'b': '2'}, statement: ReportBands(body: 'S'));
    const french = DesignPart.document('fr', 'invoice');
    var next = french.put(designs, {'header': 'Facture', 'layout': '<page/>'});
    expect(french.of(next), {'header': 'Facture', 'layout': '<page/>'});
    next = withChangedParts(next, const SeenChanges(seen: {}, changed: {'text::a': null, 'address_window': 'right'}));
    expect((next.header, next.statement.body), ('H', 'S'));
    expect(next.texts, {'b': '2'});
    expect(next.addressWindow, AddressWindow.right);
    expect(french.of(french.put(next, null)), isNull);
  });
}
