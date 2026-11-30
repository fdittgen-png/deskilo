// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4535 -- the mention an invoice prints for a legal form and its capital, and what today's free text says read
// against a country's list. A legal form is a national term: the abbreviation is printed as listed.
import 'package:deskilo/core/jurisdiction/legal_mention.dart';
import 'package:deskilo_jurisdiction_api/deskilo_jurisdiction_api.dart';
import 'package:flutter_test/flutter_test.dart';

const _sarl = LegalFormEntry(code: 'sarl', abbreviation: 'SARL', name: 'Société à responsabilité limitée', takesCapital: true);
const _sas = LegalFormEntry(code: 'sas', abbreviation: 'SAS', name: 'Société par actions simplifiée', takesCapital: true);
const _sasu = LegalFormEntry(code: 'sasu', abbreviation: 'SASU', name: 'Société par actions simplifiée unipersonnelle', takesCapital: true);
const _ei = LegalFormEntry(code: 'ei', abbreviation: 'EI', name: 'Entreprise individuelle');
const _list = [_sarl, _sas, _sasu, _ei];

void main() {
  group('the mention', () {
    test('a form with a capital prints it through the seller\'s phrase', () {
      expect(composeLegalMention(_sarl, capitalTemplate: '{form} au capital de {amount}', amount: '7 500 €'), 'SARL au capital de 7 500 €');
      expect(composeLegalMention(_sarl, capitalTemplate: '{form}, Stammkapital {amount}', amount: '25.000 €'), 'SARL, Stammkapital 25.000 €');
    });

    test('a form that takes no capital, or no capital given, prints the abbreviation alone', () {
      expect(composeLegalMention(_ei, capitalTemplate: '{form} au capital de {amount}', amount: '1 €'), 'EI');
      expect(composeLegalMention(_sarl, capitalTemplate: '{form} au capital de {amount}'), 'SARL');
    });
  });

  group('today\'s text read against the list', () {
    int? capital(String text) => classifyLegacyLegalForm(text, _list)?.capitalMinor;

    test('the form it starts with, and the capital it states', () {
      expect(classifyLegacyLegalForm('SARL au capital de 7 500 €', _list)?.entry.code, 'sarl');
      expect(capital('SARL au capital de 7 500 €'), 750000);
      expect(capital('sarl au capital de 7.500,50 EUR'), 750050);
      expect(capital('SARL capital 10000'), 1000000);
      expect(capital('SARL capital 7,500'), 750000, reason: 'a three-digit tail after a separator is a thousands group');
      expect(capital('SARL'), isNull);
    });

    test('the longest abbreviation wins, and a word that only starts with one is not it', () {
      expect(classifyLegacyLegalForm('SASU au capital de 1 000 €', _list)?.entry.code, 'sasu');
      expect(classifyLegacyLegalForm('SAS au capital de 1 000 €', _list)?.entry.code, 'sas');
      expect(classifyLegacyLegalForm('SARLX', _list), isNull);
      expect(classifyLegacyLegalForm('Entreprise de plomberie', _list), isNull);
      expect(classifyLegacyLegalForm('', _list), isNull);
    });

    test('a form that takes no capital states none', () {
      expect(classifyLegacyLegalForm('EI 500', _list)?.capitalMinor, isNull);
    });
  });
}
