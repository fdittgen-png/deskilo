// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business to try things out in is called a test business and marked "Test"; the other one is the real business. No text
// of the app and no page of the guide calls either of them by a word of software makers: DEV, PROD, development or
// production. This holds the texts and the guides of the five languages to it.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The words a reader does not meet as the name of a business, for each language. The two abbreviations are capitals only:
/// "dev" stands inside many honest words.
final Map<String, RegExp> _words = {
  'en': _pattern(r'[Dd]evelopment|DEVELOPMENT|[Pp]roduction'),
  'de': _pattern(r'Entwicklung\w*|ENTWICKLUNG|[Pp]rodukti(?:on|v)\w*'),
  'fr': _pattern(r'[Dd]éveloppement|DÉVELOPPEMENT|[Pp]roduction'),
  'es': _pattern(r'[Dd]esarrollo|DESARROLLO|[Pp]roducción'),
  'it': _pattern(r'[Ss]viluppo|SVILUPPO|[Pp]roduzione'),
};

/// [words] of one language and the two abbreviations, each as a whole word.
RegExp _pattern(String words) => RegExp('(?<![\\p{L}\\p{N}_])(?:DEV|PROD|$words)(?![\\p{L}\\p{N}_])', unicode: true);

/// The texts that hold one of the words and speak of something else, each with what it speaks of.
const Map<String, String> _otherMeaning = {
  'accountingExportDevelopment': 'the mark in the name of the file itself',
  'developmentWatermark': 'the mark printed on the documents of a test business, which keep their form',
  'einvoiceEnvProd': 'the live side of an e-invoicing platform and its keys',
  'eInvoiceTestFieldsHelp': 'the live keys of an e-invoicing platform',
  'einvoiceTestAccepted': 'the authorisation a national platform gives',
  'nationalChannelsIntro': 'the authorisation a national platform gives',
  'nationalChannelsAuthorised': 'the authorisation a national platform gives',
  'nationalChannelsKeptOpen': 'the authorisation a national platform gives',
  'nationalChannelsChanged': 'the authorisation a national platform gives',
  'nationalChannelsWaiting': 'the authorisation a national platform gives',
  'setupGrowEinvoicingChannel': 'the authorisation a national platform gives',
  'payOnlineTestKeys': 'the live keys of a payment provider, as French names them',
  'setupOnlineKeyLive': 'the live keys of a payment provider, as French names them',
  'setupOnlineTestLiveKeys': 'the live keys of a payment provider, as French names them',
  'setupOnlineTestUnverified': 'the live keys of a payment provider, as French names them',
  'tillGapTseTest': 'the security device of a till, which its maker gives out for tests and for live work',
  'tillTseLive': 'the security device of a till, which its maker gives out for tests and for live work',
  'biEvolutionTitle': 'how a figure moves over time, in German',
  'sessionStarterPersonal': 'a kind of session: personal development',
};

/// The sentences of the guide that hold one of the words and speak of something else: a part of the line, and of what.
const Map<String, String> _otherMeaningInGuide = {
  'production authorisation of the national platform': 'the authorisation a national platform gives',
  'Produktivzulassung der nationalen Plattform': 'the authorisation a national platform gives',
  'autorisation de production de la plateforme nationale': 'the authorisation a national platform gives',
  'autorización de producción de la plataforma nacional': 'the authorisation a national platform gives',
  'autorizzazione di produzione della piattaforma nazionale': 'the authorisation a national platform gives',
  'A second test endpoint, for development.': 'a test address of the tax office',
  'Ein zweiter Test-Endpunkt, für die Entwicklung.': 'a test address of the tax office',
  'Un second point de terminaison de test, pour le développement.': 'a test address of the tax office',
  'Un segundo endpoint de prueba, para desarrollo.': 'a test address of the tax office',
  'Un secondo endpoint di prova, per lo sviluppo.': 'a test address of the tax office',
  'the production endpoint': 'the live address of the tax office',
  'den Produktiv-Endpunkt': 'the live address of the tax office',
  'le point de terminaison de production': 'the live address of the tax office',
  'al endpoint de producción': 'the live address of the tax office',
  "all'endpoint di produzione": 'the live address of the tax office',
  'files marked DEV': 'the mark in the name of the file itself',
  'mit DEV gekennzeichnete Dateien': 'the mark in the name of the file itself',
  'des fichiers marqués DEV': 'the mark in the name of the file itself',
  'archivos marcados DEV': 'the mark in the name of the file itself',
  'file contrassegnati DEV': 'the mark in the name of the file itself',
  'choisit **Test** ou **Production**': 'the security device of a till',
  'elige **Prueba** o **Producción**': 'the security device of a till',
  'sceglie **Test** o **Produzione**': 'the security device of a till',
  'une TSE connectée en production': 'the security device of a till',
  'una TSE collegata in produzione': 'the security device of a till',
  'clés de test et de production': 'the live keys of a payment provider, as French names them',
  'des clés de production': 'the live keys of a payment provider, as French names them',
};

void main() {
  for (final MapEntry(key: language, value: words) in _words.entries) {
    test('no text calls a business DEV, PROD, development or production ($language)', () {
      final found = <String>[];
      for (final file in filesWithExtension('lib/l10n/_fragments', '.arb')) {
        if (!file.path.endsWith('_$language.arb')) continue;
        final texts = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        for (final MapEntry(:key, :value) in texts.entries) {
          // What a person types in the search is never shown, and the old words must still find the pages.
          if (key.startsWith('@') || key.startsWith('searchWords') || value is! String) continue;
          if (words.hasMatch(value) && !_otherMeaning.containsKey(key)) found.add('$key: $value');
        }
      }
      expect(found, isEmpty, reason: 'Say "Test" and "Real" in the words of the language.\n${found.join('\n')}');
    });

    test('no page of the guide calls a business DEV, PROD, development or production ($language)', () {
      final found = <String>[];
      for (final page in markdownFiles('docs/guide')) {
        if (!page.path.endsWith('.$language.md')) continue;
        for (final (index, line) in page.readAsLinesSync().indexed) {
          if (words.hasMatch(line) && !_otherMeaningInGuide.keys.any(line.contains)) {
            found.add('${page.path}:${index + 1}: $line');
          }
        }
      }
      expect(found, isEmpty, reason: 'Say "Test" and "Real" in the words of the language.\n${found.join('\n')}');
    });
  }

  test('every exception still holds one of the words', () {
    final texts = <String, List<String>>{};
    for (final file in filesWithExtension('lib/l10n/_fragments', '.arb')) {
      final language = file.path.split('_').last.split('.').first;
      for (final MapEntry(:key, :value) in (jsonDecode(file.readAsStringSync()) as Map<String, dynamic>).entries) {
        if (value is String && (_words[language]?.hasMatch(value) ?? false)) (texts[key] ??= []).add(value);
      }
    }
    expect(_otherMeaning.keys.where((key) => !texts.containsKey(key)), isEmpty);
    final guide = [for (final page in markdownFiles('docs/guide')) page.readAsStringSync()].join('\n');
    expect(_otherMeaningInGuide.keys.where((part) => !guide.contains(part)), isEmpty);
  });
}
