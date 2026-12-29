// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The word the list of a project says of an invoice: each state of the server its own, a rest that was given up never
// "paid", and a word this app does not know is said as unknown.
import 'package:deskilo/features/projects/domain/project_document.dart';
import 'package:deskilo/features/projects/presentation/project_documents.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// An invoice of a project that stands in the server's [state].
ProjectDocument _invoice(String state) => ProjectDocument(
  kind: ProjectDocumentKind.invoice,
  kindWire: 'invoice',
  id: 'i-1',
  day: '2026-05-13',
  currency: 'EUR',
  state: state,
);

void main() {
  test('a rest that was given up has its own word in five languages', () {
    const words = {
      'en': 'Rest given up',
      'fr': 'Reste abandonné',
      'de': 'Rest erlassen',
      'es': 'Resto condonado',
      'it': 'Resto abbuonato',
    };
    for (final MapEntry(key: language, value: word) in words.entries) {
      final l10n = lookupAppLocalizations(Locale(language));
      expect(projectDocumentStateLabel(l10n, _invoice('given_up')), word);
    }
  });

  test('a state of a newer server is said as unknown, never as paid', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(projectDocumentStateLabel(l10n, _invoice('word_of_later')), l10n.unknownWireValue('word_of_later'));
    expect(l10n.unknownWireValue('given_up').toLowerCase(), isNot(contains('paid')), reason: 'as an older app says it');
  });
}
