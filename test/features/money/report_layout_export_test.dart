// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Export XML" always gives a file: the layout of the document, else the standard letter it would be printed with, in the
// language that is edited. A document that has neither does not offer it.
import 'dart:convert';

import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/address_window.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor;

const _export = ValueKey('report-layout-export');

void main() {
  /// The files the editor saved, by name.
  late Map<String, String> saved;

  setUp(() => saved = {});

  /// Opens the editor of a workspace whose report template is [template].
  Future<void> pump(WidgetTester tester, {InvoicePdfTemplate template = InvoicePdfTemplate.empty}) async {
    final money = await seededMoney();
    money.pdfTemplate = template;
    await pumpInvoices(
      tester,
      money: money,
      workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'reportLayouts': true}),
      saver: ({required bytes, required fileName}) async {
        saved[fileName] = utf8.decode(bytes);
        return 'Download/$fileName';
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

  /// The standard letter of [kindId] in the words of [l10n], from its first sign to its last; the workspace of the test is
  /// a German one.
  String standard(String kindId, AppLocalizations l10n, {String country = 'DE'}) => resolveLayoutXmlFor(
      template: InvoicePdfTemplate.empty, kindId: kindId, letterStandard: true, l10n: l10n, countryCode: country)!
      .trim();

  testWidgets('without a layout the standard letter is exported, and the file can be imported', (tester) async {
    await pump(tester);
    await tap(tester, _export);
    final file = saved.values.single;
    expect(saved.keys.single, startsWith('deskilo-report-layout-invoice'));
    final back = parseReportLayoutFile(file,
        sample: sampleReportData(englishL10n), expectedKind: reportKindById('invoice'));
    expect(back.layoutXml, standard('invoice', englishL10n));
  });

  testWidgets('it is written in the language that is edited', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const ValueKey('invoice-template-lang-fr')));
    await tester.pumpAndSettle();
    await tap(tester, _export);
    expect(layoutTextOf(saved.values.single), standard('invoice', AppLocalizationsFr()));
  });

  testWidgets('a document with bands of its own still gives the standard letter, with the chosen window', (tester) async {
    await pump(
      tester,
      template: const InvoicePdfTemplate(
        body: 'My own words',
        addressWindow: AddressWindow.right,
      ),
    );
    await tap(tester, _export);
    expect(layoutTextOf(saved.values.single), standard('invoice', englishL10n, country: 'FR'));
  });

  testWidgets('a layout of its own is exported as it is, readable or not', (tester) async {
    const own = '<report-layout><body>{% if total < 2 %}<blink/>{% endif %}</body></report-layout>';
    await pump(tester, template: const InvoicePdfTemplate(layouts: {'invoice': own}));
    await tap(tester, _export);
    expect(layoutTextOf(saved.values.single), own);
  });

  testWidgets('a document with neither a layout nor a letter offers the import alone', (tester) async {
    await pump(tester);
    await tap(tester, const ValueKey('invoice-template-doc-badges'));
    await tester.dragUntilVisible(find.byKey(const ValueKey('report-layout-import')), find.byType(Scrollable).first,
        const Offset(0, -300));
    expect(find.byKey(_export), findsNothing);
  });
}
