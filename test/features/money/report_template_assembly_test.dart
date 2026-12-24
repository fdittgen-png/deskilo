// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Saving the report editor writes the stored template with this
// session's edits folded in, and nothing else changed: documents,
// layouts, languages and the continuation strip it did not touch are
// kept exactly as they were.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_template_assembly.dart';
import 'package:flutter_test/flutter_test.dart';

const _layout = '<report-layout/>';

const _stored = InvoicePdfTemplate(
  header: 'H',
  body: 'B',
  footer: 'F',
  continuation: 'page {{ page }}',
  proforma: ReportBands(header: 'PH'),
  extraDocs: {'agreement': ReportBands(body: 'AB')},
  layouts: {'statement': _layout},
  texts: {'greeting': 'Hello'},
  translations: {
    'fr': InvoicePdfTemplate(header: 'FR-H', texts: {'greeting': 'Bonjour'}),
    'nl': InvoicePdfTemplate(header: 'NL-H'),
  },
);

/// A standard design that no draft of these tests has.
ReportBands _standardOf(String lang, String doc) => ReportBands(header: 'Standard $lang', body: doc);

void main() {
  test('nothing edited saves the stored template unchanged', () {
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {},
      reminderLevels: 2,
    );
    expect(saved.toJson(), _stored.toJson());
  });

  test('editing one document keeps what the session never touched', () {
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {
        'invoice': ReportBands(header: 'H2', body: 'B', footer: 'F', continuation: 'page {{ page }}'),
      },
      reminderLevels: 2,
    );
    expect(saved.header, 'H2');
    expect(saved.continuation, 'page {{ page }}');
    // Another document's positioned layout, untouched this session.
    expect(saved.layoutFor('statement'), _layout);
    expect(saved.proforma.header, 'PH');
    expect(saved.extraDocs['agreement']?.body, 'AB');
    // An overlay in a language the editor does not offer.
    expect(saved.translations['nl']?.header, 'NL-H');
    expect(saved.translations['fr']?.header, 'FR-H');
    expect(saved.texts, {'greeting': 'Hello'});
  });

  test('drafts land on their document, language and reminder level', () {
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {
        'r2': ReportBands(body: 'second reminder'),
        'agreement': ReportBands(body: 'AB2'),
        'fr|proforma': ReportBands(header: 'FR-PH'),
        // Beyond the configured levels: no such document.
        'r3': ReportBands(body: 'ignored'),
      },
      reminderLevels: 2,
    );
    expect(saved.reminderBands(2)?.body, 'second reminder');
    expect(saved.reminderBands(1), isNull);
    expect(saved.reminderBands(3), isNull);
    expect(saved.extraDocs['agreement']?.body, 'AB2');
    expect(saved.translations['fr']?.proforma.header, 'FR-PH');
    expect(saved.translations['fr']?.header, 'FR-H');
    expect(saved.translations['fr']?.texts, {'greeting': 'Bonjour'});
  });

  test('layouts and texts: replaced, removed, per language', () {
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {},
      layoutDrafts: const {'statement': '', 'invoice': _layout},
      textDrafts: const {
        '': {'greeting': 'Hi'},
        'de': {'greeting': 'Hallo'},
      },
      reminderLevels: 0,
    );
    expect(saved.layoutFor('statement'), isNull);
    expect(saved.layoutFor('invoice'), _layout);
    expect(saved.texts, {'greeting': 'Hi'});
    expect(saved.translations['de']?.texts, {'greeting': 'Hallo'});
    expect(saved.translations['de']?.hasBands, isFalse);
  });

  test('a layout belongs to the language it was edited in', () {
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {},
      layoutDrafts: const {'fr|statement': '<report-layout margin="1mm"/>', 'es|invoice': _layout},
      reminderLevels: 0,
    );
    expect(saved.layouts, _stored.layouts);
    expect(saved.forLocale('fr').layoutFor('statement'), '<report-layout margin="1mm"/>');
    expect(saved.translations['fr']?.header, 'FR-H');
    expect(saved.forLocale('es').layoutFor('invoice'), _layout, reason: 'nothing else of the language was touched');
    final removed = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: saved,
      drafts: const {},
      layoutDrafts: const {'fr|statement': ''},
      reminderLevels: 0,
    );
    expect(removed.forLocale('fr').layoutFor('statement'), _layout, reason: 'it prints the base again');
  });

  test('the strip of page 2 is stored as the draft has it, an empty one too', () {
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {'invoice': ReportBands(header: 'H', continuation: 'C2')},
      reminderLevels: 0,
    );
    expect(saved.continuation, 'C2');
    final emptied = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: _stored,
      drafts: const {'invoice': ReportBands(header: 'H')},
      reminderLevels: 0,
    );
    expect(emptied.continuation, '');
  });

  test('bands that say what would print without them are stored as none', () {
    final standard = _standardOf('', 'invoice');
    InvoicePdfTemplate saved(Map<String, ReportBands> drafts, {InvoicePdfTemplate stored = InvoicePdfTemplate.empty}) =>
        assembleReportTemplate(shipped: const ShippedDesigns(_standardOf), stored: stored, drafts: drafts, reminderLevels: 2);

    expect(saved({'invoice': ReportBands(header: '${standard.header}\n', body: ' ${standard.body}')}).hasBands, isFalse);
    expect(saved({'r2': _standardOf('', 'r2')}).reminderBands(2), isNull);
    expect(saved({'agreement': _standardOf('', 'agreement')}).docBands('agreement'), isNull);
    expect(saved({'fr|statement': _standardOf('fr', 'statement')}).forLocale('fr').statement.hasBands, isFalse);
    expect(saved({'invoice': ReportBands(header: standard.header, body: standard.body, continuation: 'S')}).continuation,
        'S', reason: 'all four parts are compared');
  });

  test('a language is compared with the design of the default language as it is saved', () {
    const old = ReportBands(header: 'Old');
    const next = ReportBands(header: 'New');
    final saved = assembleReportTemplate(
      shipped: const ShippedDesigns(_standardOf),
      stored: const InvoicePdfTemplate(header: 'Old'),
      drafts: {'invoice': next, 'fr|invoice': next, 'de|invoice': old, 'es|invoice': _standardOf('es', 'invoice')},
      reminderLevels: 0,
    );
    expect(saved.translations['fr']!.hasBands, isFalse);
    expect(saved.translations['de']!.header, 'Old');
    expect(saved.translations['es']!.header, 'Standard es', reason: 'without them the changed base would print');
  });

  test('a proforma is compared with the design of the invoice', () {
    const bands = ReportBands(header: 'Mine');
    InvoicePdfTemplate saved(ReportBands proforma) => assembleReportTemplate(
        shipped: const ShippedDesigns(_standardOf), stored: const InvoicePdfTemplate(header: 'Mine'), drafts: {'proforma': proforma}, reminderLevels: 0);
    expect(saved(bands).proforma.hasBands, isFalse);
    expect(saved(_standardOf('', 'proforma')).proforma.hasBands, isTrue);
  });
}
