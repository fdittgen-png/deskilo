// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A layout and a design from a file are part of the draft: they belong to the language they were made for, replacing one
// asks first, undo takes it back, and leaving the page does not lose it without a question.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_design_file.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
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

  /// Opens the editor of a workspace whose report template is [template].
  Future<void> pump(WidgetTester tester, {InvoicePdfTemplate template = InvoicePdfTemplate.empty}) async {
    money = await seededMoney()
      ..pdfTemplate = template;
    await pumpInvoices(
      tester,
      money: money,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'reportLayouts': true}),
      picker: (group) async => XFile.fromData(Uint8List.fromList(utf8.encode(picked)), name: 'file'),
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
      expect(find.byKey(const ValueKey('report-layout-preview')), findsOneWidget);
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
}
