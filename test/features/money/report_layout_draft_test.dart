// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A layout and a design from a file are part of the draft: they belong to the language they were made for, replacing one
// asks first, undo takes it back, and leaving the page does not lose it without a question.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_design_file.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart' show defaultBandsForDoc, presetsForDoc;
import 'package:deskilo/features/money/presentation/widgets/report_editor_dialogs.dart' show reportLanguageName;
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor;

const _import = ValueKey('report-layout-import');
const _remove = ValueKey('report-layout-remove');
const _undo = ValueKey('report-designer-undo');
const _redo = ValueKey('report-designer-redo');
const _confirm = ValueKey('report-designer-replace-confirm');
const _cancel = ValueKey('report-editor-dialogs-cancel');
const _french = ValueKey('invoice-template-lang-fr');
const _importDesign = ValueKey('report-design-import');

/// A layout of the invoice that prints [text].
String _layout(String text) => '<report-layout><body><text>$text</text></body></report-layout>';

/// The file of a layout of the invoice that prints [text] in [language], with the [texts] it brings.
String _layoutFile(String text, {String language = '', Map<String, String> texts = const {}}) => buildReportLayoutFile(
    kind: reportKindById('invoice')!,
    language: language,
    workspaceName: 'Test Space',
    layoutXml: _layout(text),
    texts: texts,
    exportedAt: DateTime.utc(2026, 12, 24));

/// The file of a design of the invoice with [bands] in [language].
String _designFile(ReportBands bands, {String language = ''}) => buildReportDesignFile(
    kind: reportKindById('invoice')!,
    language: language,
    workspaceName: 'Test Space',
    bands: bands,
    exportedAt: DateTime.utc(2026, 12, 24));

void main() {
  late DemoMoney money;

  /// What the next pick of a file gives.
  late String picked;

  /// What the last export wrote.
  late String exported;

  /// Opens the editor of a workspace whose report template is [template].
  Future<void> pump(WidgetTester tester, {InvoicePdfTemplate template = InvoicePdfTemplate.empty}) async {
    money = await seededMoney()
      ..pdfTemplate = template;
    await pumpInvoices(
      tester,
      money: money,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'reportLayouts': true}),
      picker: (group) async => XFile.fromData(Uint8List.fromList(utf8.encode(picked)), name: 'file'),
      saver: ({required bytes, required fileName}) async {
        exported = utf8.decode(bytes);
        return fileName;
      },
    );
    await openEditor(tester);
  }

  /// Brings the widget with [key] into view and taps it.
  Future<void> tap(WidgetTester tester, Key key) async {
    if (find.byKey(key).evaluate().isEmpty) {
      await tester.dragUntilVisible(find.byKey(key), find.byType(Scrollable).first, const Offset(0, -300));
    }
    await tester.ensureVisible(find.byKey(key));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(key));
    await tester.pumpAndSettle();
  }

  /// Saves the editor and returns what is stored then.
  Future<InvoicePdfTemplate> save(WidgetTester tester) async {
    await tap(tester, const ValueKey('invoice-template-save'));
    return money.pdfTemplate;
  }

  group('a layout is part of the draft', () {
    testWidgets('an imported layout is unsaved work: leaving asks', (tester) async {
      await pump(tester);
      picked = _layoutFile('One');
      await tap(tester, _import);
      expect(find.byKey(_confirm), findsNothing, reason: 'there was nothing to replace');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('report-designer-discard')), findsOneWidget);
    });

    testWidgets('undo takes the layout and its texts back, redo brings both', (tester) async {
      await pump(tester, template: const InvoicePdfTemplate(texts: {'greeting': 'Hello'}));
      picked = _layoutFile('One', texts: {'greeting': 'Dear all', 'season': 'Winter'});
      await tap(tester, _import);
      await tap(tester, _undo);
      expect(find.byKey(_remove), findsNothing);
      await tap(tester, _redo);
      expect(find.byKey(_remove), findsOneWidget);
      await tap(tester, _undo);
      final saved = await save(tester);
      expect(saved.layouts, isEmpty);
      expect(saved.texts, {'greeting': 'Hello'});
    });

    testWidgets('a layout imported while French is edited is the French one', (tester) async {
      await pump(tester, template: InvoicePdfTemplate(layouts: {'invoice': _layout('Base')}));
      await tap(tester, _french);
      picked = _layoutFile('Bonjour', language: 'fr');
      await tap(tester, _import);
      expect(find.byKey(_confirm), findsNothing, reason: 'French had no layout of its own');
      final saved = await save(tester);
      expect(saved.layoutFor('invoice'), _layout('Base'));
      expect(saved.forLocale('fr').layoutFor('invoice'), _layout('Bonjour'));
    });

    testWidgets('a language without a layout of its own says whose it prints, and has none to remove', (tester) async {
      await pump(tester, template: InvoicePdfTemplate(layouts: {'invoice': _layout('Base')}));
      expect(find.byKey(const ValueKey('report-layout-inherited')), findsNothing);
      await tap(tester, _french);
      await tester.dragUntilVisible(find.byKey(_import), find.byType(Scrollable).first, const Offset(0, -300));
      expect(find.byKey(const ValueKey('report-layout-inherited')), findsOneWidget);
      expect(find.byKey(_remove), findsNothing);
      await tap(tester, const ValueKey('invoice-template-quick-preview'));
      expect(find.text('Base'), findsOneWidget);
    });

    testWidgets('removing asks first, and undo brings the layout back', (tester) async {
      await pump(tester, template: InvoicePdfTemplate(layouts: {'invoice': _layout('Base')}));
      await tap(tester, _remove);
      await tap(tester, _cancel);
      expect(find.byKey(_remove), findsOneWidget);
      await tap(tester, _remove);
      await tap(tester, _confirm);
      expect(find.byKey(_remove), findsNothing);
      await tap(tester, _undo);
      expect(find.byKey(_remove), findsOneWidget);
      expect((await save(tester)).layoutFor('invoice'), _layout('Base'));
    });

    testWidgets('replacing a layout asks once the file is known to be good', (tester) async {
      await pump(tester, template: InvoicePdfTemplate(layouts: {'invoice': _layout('Base')}));
      picked = _layoutFile('One').replaceFirst('<text>One</text>', '<blink/>');
      await tap(tester, _import);
      expect(find.byKey(_confirm), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      picked = _layoutFile('One');
      await tap(tester, _import);
      await tap(tester, _cancel);
      await tap(tester, _import);
      await tap(tester, _confirm);
      expect((await save(tester)).layoutFor('invoice'), _layout('One'));
    });

    testWidgets('the design file asks after it was read too', (tester) async {
      await pump(tester, template: const InvoicePdfTemplate(header: '# Mine'));
      picked = 'no design';
      await tap(tester, _importDesign);
      expect(find.byKey(_confirm), findsNothing);
      expect(find.byType(SnackBar), findsOneWidget);
      picked = _designFile(const ReportBands(header: '# Theirs'));
      await tap(tester, _importDesign);
      await tap(tester, _confirm);
      expect((await save(tester)).header, '# Theirs');
    });
  });

  group('a file lands in the language it names', () {
    const base = InvoicePdfTemplate(header: '# Mine');
    final french = base.withTranslation('fr', const InvoicePdfTemplate(header: '# A moi'));

    testWidgets('a French design asks once and names French; "No" changes nothing', (tester) async {
      await pump(tester, template: base);
      picked = _designFile(const ReportBands(header: '# Bonjour'), language: 'fr');
      await tap(tester, _importDesign);
      expect(find.text('This file is the design for French. Import it there?'), findsOneWidget);
      await tap(tester, _cancel);
      expect(find.textContaining('Design imported'), findsNothing);
      expect(tester.widget<ChoiceChip>(find.byKey(_french)).selected, isFalse);
      expect((await save(tester)).toJson(), base.toJson());
    });

    testWidgets('"Yes" opens French and imports there, as one step of undo', (tester) async {
      await pump(tester, template: french);
      picked = _designFile(const ReportBands(header: '# Bonjour', continuation: 'Page 2'), language: 'fr');
      await tap(tester, _importDesign);
      expect(find.textContaining('The design that stands there is replaced.'), findsOneWidget);
      await tap(tester, _confirm);
      expect(find.byKey(_confirm), findsNothing, reason: 'one question, never two');
      expect(tester.widget<ChoiceChip>(find.byKey(_french)).selected, isTrue);
      await tap(tester, _undo);
      await tap(tester, const ValueKey('report-design-export'));
      expect(parseReportDesignFile(exported).bands.header, '# A moi');
      await tap(tester, _redo);
      final saved = await save(tester);
      expect(saved.header, '# Mine');
      final overlay = saved.translations['fr']!;
      expect((overlay.header, overlay.continuation), ('# Bonjour', 'Page 2'));
    });

    testWidgets('a design of the default language finds its way back from French', (tester) async {
      await pump(tester, template: french);
      await tap(tester, _french);
      picked = _designFile(const ReportBands(header: '# Theirs'));
      await tap(tester, _importDesign);
      expect(find.textContaining('the design for Default (all languages).'), findsOneWidget);
      await tap(tester, _confirm);
      final saved = await save(tester);
      expect((saved.header, saved.translations['fr']?.header), ('# Theirs', '# A moi'));
    });

    testWidgets('a layout and the texts it brings land in its language too', (tester) async {
      await pump(tester, template: InvoicePdfTemplate(layouts: {'invoice': _layout('Base')}, texts: {'greeting': 'Hello'}));
      picked = _layoutFile('Bonjour', language: 'fr', texts: {'greeting': 'Salut'});
      await tap(tester, _import);
      expect(find.text('This file is the layout for French. Import it there?'), findsOneWidget,
          reason: 'French has no layout of its own to replace');
      await tap(tester, _confirm);
      final saved = await save(tester);
      expect(saved.layoutFor('invoice'), _layout('Base'));
      expect(saved.texts, {'greeting': 'Hello'});
      expect(saved.forLocale('fr').layoutFor('invoice'), _layout('Bonjour'));
      expect(saved.translations['fr']?.texts, {'greeting': 'Salut'});
    });

    testWidgets('a layout that replaces the one of the other language says so in the same question', (tester) async {
      await pump(tester,
          template: base.withTranslation('fr', InvoicePdfTemplate(layouts: {'invoice': _layout('Ancien')})));
      picked = _layoutFile('Bonjour', language: 'fr');
      await tap(tester, _import);
      expect(find.textContaining('The layout that stands there is replaced.'), findsOneWidget);
      await tap(tester, _confirm);
      expect(find.byKey(_confirm), findsNothing, reason: 'one question, never two');
      expect((await save(tester)).forLocale('fr').layoutFor('invoice'), _layout('Bonjour'));
    });

    testWidgets('a file that names no language is for the one on the screen, without a question', (tester) async {
      await pump(tester, template: base);
      await tap(tester, _french);
      picked = _designFile(const ReportBands(header: '# Bonjour')).replaceFirst('  "language": "",\n', '');
      await tap(tester, _importDesign);
      picked = _layoutFile('Bonjour').replaceFirst(' language=""', '');
      await tap(tester, _import);
      expect(find.byKey(_confirm), findsNothing);
      final french = (await save(tester)).translations['fr']!;
      expect((french.header, french.layoutFor('invoice')), ('# Bonjour', _layout('Bonjour')));
    });

    testWidgets('a language the editor does not offer is refused by its name', (tester) async {
      await pump(tester, template: base);
      for (final (key, file) in [
        (_importDesign, _designFile(const ReportBands(header: '# Hallo'), language: 'nl')),
        (_import, _layoutFile('Hallo', language: 'nl')),
      ]) {
        picked = file;
        await tap(tester, key);
        expect(find.byKey(_confirm), findsNothing);
        expect(find.text('This file is for Dutch. The report editor does not offer that language.'), findsOneWidget);
        ScaffoldMessenger.of(tester.element(find.byKey(const ValueKey('report-editor-page')))).clearSnackBars();
        await tester.pumpAndSettle();
      }
      expect((await save(tester)).toJson(), base.toJson());
    });
  });

  test('a language is named in words, an unknown code as the file writes it, cut to a sentence', () {
    expect(reportLanguageName(englishL10n, ''), 'Default (all languages)');
    expect(reportLanguageName(englishL10n, 'it'), 'Italian');
    expect(reportLanguageName(englishL10n, 'fr-CA'), 'fr-CA');
    expect(reportLanguageName(englishL10n, 'x' * 5000), '${'x' * 40}…');
  });

  group('the strip of page 2 belongs to the design', () {
    const mine = InvoicePdfTemplate(header: '# Mine', body: 'B', footer: 'F', continuation: 'My strip');

    testWidgets('the export writes it, and the file brings it back', (tester) async {
      await pump(tester, template: mine);
      await tap(tester, const ValueKey('report-design-export'));
      expect(parseReportDesignFile(exported).bands.continuation, 'My strip');
    });

    testWidgets('an import brings the strip of the file, and undo the old one', (tester) async {
      await pump(tester, template: mine);
      picked = _designFile(const ReportBands(header: '# Theirs', continuation: 'Their strip'));
      await tap(tester, _importDesign);
      await tap(tester, _confirm);
      await tap(tester, _undo);
      await tap(tester, const ValueKey('report-design-export'));
      expect(parseReportDesignFile(exported).bands.continuation, 'My strip');
      await tap(tester, _redo);
      final saved = await save(tester);
      expect((saved.header, saved.continuation), ('# Theirs', 'Their strip'));
    });

    testWidgets('a file whose strip is empty empties it', (tester) async {
      await pump(tester, template: mine);
      picked = _designFile(const ReportBands(header: '# Theirs'));
      await tap(tester, _importDesign);
      await tap(tester, _confirm);
      expect((await save(tester)).continuation, '');
    });

    testWidgets('"Reset" takes the own strip away, and the standard prints with its own', (tester) async {
      const old = ReportBands(header: '# Mine', continuation: 'My strip');
      final standard = defaultBandsForDoc('statement', englishL10n).continuation;
      expect(standard, isNotEmpty);
      await pump(tester, template: mine.copyWith(statement: old));
      await tap(tester, const ValueKey('invoice-template-doc-statement'));
      await tap(tester, const ValueKey('invoice-template-reset'));
      await tap(tester, _confirm);
      final saved = await save(tester);
      expect(saved.statement.hasBands, isFalse);
      expect(saved.continuation, 'My strip', reason: 'another document');
    });

    testWidgets('a preset without a strip leaves the one that is there', (tester) async {
      final preset = presetsForDoc('invoice', englishL10n).firstWhere((p) => p.bands.continuation.isEmpty);
      await pump(tester, template: mine);
      await tap(tester, const ValueKey('invoice-template-presets'));
      await tap(tester, ValueKey('invoice-template-preset-${preset.id}'));
      await tap(tester, _confirm);
      final saved = await save(tester);
      expect(saved.header, preset.bands.header.trim());
      expect(saved.continuation, 'My strip');
    });

    testWidgets('a language that is cleared prints the default design again', (tester) async {
      await pump(tester,
          template: mine.withTranslation('fr', const InvoicePdfTemplate(header: '# A moi', continuation: 'Ma bande')));
      await tap(tester, _french);
      await tap(tester, const ValueKey('invoice-template-clear-overlay'));
      final french = (await save(tester)).forLocale('fr');
      expect((french.header, french.continuation), ('# Mine', 'My strip'));
    });

    testWidgets('a strip alone is no design: emptied fields print the built-in layout', (tester) async {
      await pump(tester, template: mine);
      await tester.tap(find.byIcon(Icons.code));
      await tester.pumpAndSettle();
      for (final band in ['header', 'body', 'footer']) {
        final field = find.byKey(ValueKey('invoice-template-$band'));
        await tester.ensureVisible(field);
        await tester.enterText(field, '');
        await tester.pumpAndSettle();
      }
      expect((await save(tester)).invoiceBands.hasBands, isFalse);
    });
  });
}
