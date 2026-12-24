// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The designer opens on what prints: a document without a design of its own shows the design that stands in its place,
// says whose it is, and stores nothing before somebody changes it.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_design_file.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/invoice_documents.dart' show l10nForLanguage;
import 'package:deskilo/features/money/presentation/report_defaults.dart' show defaultBandsForDoc;
import 'package:deskilo/features/money/presentation/widgets/report_visual_line.dart';
import 'package:file_selector/file_selector.dart' show XFile;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor;

const _header = ValueKey('invoice-template-header');
const _body = ValueKey('invoice-template-body');
const _footer = ValueKey('invoice-template-footer');
const _reset = ValueKey('invoice-template-reset');
const _undo = ValueKey('report-designer-undo');
const _confirm = ValueKey('report-designer-replace-confirm');
const _discard = ValueKey('report-designer-discard');
const _notice = ValueKey('report-design-notice');
const _french = ValueKey('invoice-template-lang-fr');
const _frenchOwn = ValueKey('invoice-template-lang-own-fr');
const _layout = '<report-layout><body><text>Mine</text></body></report-layout>';

void main() {
  late DemoMoney money;

  /// The file the next import reads.
  late String picked;

  /// Opens the editor on the markup of its bands, for a workspace whose report template is [template].
  Future<void> pump(WidgetTester tester,
      {InvoicePdfTemplate template = InvoicePdfTemplate.empty, bool letter = false, bool markup = true}) async {
    money = await seededMoney()
      ..pdfTemplate = template;
    await pumpInvoices(tester,
        money: money,
        workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {'reportLayouts': true, 'letterStandard': letter}),
        picker: (group) async => XFile.fromData(Uint8List.fromList(utf8.encode(picked)), name: 'file'));
    await openEditor(tester);
    if (markup) {
      await tester.tap(find.byIcon(Icons.code).first);
      await tester.pumpAndSettle();
    }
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

  /// Opens the document [doc] in the editor.
  Future<void> open(WidgetTester tester, String doc) => tap(tester, ValueKey('invoice-template-doc-$doc'));

  /// The field inside the band with [key].
  Finder field(Key key) =>
      find.descendant(of: find.byKey(key, skipOffstage: false), matching: find.byType(EditableText, skipOffstage: false));

  /// The text that stands in the band with [key].
  String band(WidgetTester tester, Key key) => tester.widget<EditableText>(field(key)).controller.text;

  /// The three bands on the page.
  List<String> bands(WidgetTester tester) => [for (final key in [_header, _body, _footer]) band(tester, key)];

  /// Writes [text] into the band with [key].
  Future<void> type(WidgetTester tester, Key key, String text) async {
    await tester.ensureVisible(field(key));
    await tester.enterText(field(key), text);
    await tester.pumpAndSettle();
  }

  /// What the page says about the design it shows; '' when it says nothing.
  String notice(WidgetTester tester) => switch (find.byKey(_notice, skipOffstage: false).evaluate().firstOrNull) {
        final found? => (found.widget as Text).data!,
        null => '',
      };

  /// Saves the editor and returns what is stored then.
  Future<InvoicePdfTemplate> save(WidgetTester tester) async {
    await tap(tester, const ValueKey('invoice-template-save'));
    return money.pdfTemplate;
  }

  /// Three bands as the page shows [shown].
  List<String> texts(ReportBands shown) => [shown.header.trim(), shown.body.trim(), shown.footer.trim()];

  final standard = defaultBandsForDoc('invoice', englishL10n);

  test('the lines of the designer give every standard design back as it is', () {
    for (final language in ['en', 'fr', 'de', 'es', 'it']) {
      for (final kind in reportKinds(reminderLevels: 3)) {
        for (final text in texts(defaultBandsForDoc(kind.id, l10nForLanguage(language)))) {
          expect(text.split('\n').map((line) => ReportVisualLine.parse(line).serialize()).join('\n').trim(), text,
              reason: '${kind.id} in $language');
        }
      }
    }
  });

  group('without a design of its own', () {
    testWidgets('a document shows the standard bands and says so; a change is added to them', (tester) async {
      await pump(tester);
      expect(bands(tester), texts(standard));
      expect(notice(tester), englishL10n.reportDesignNoticeStandard);
      await type(tester, _body, '${band(tester, _body)}\nThank you');
      expect(notice(tester), '');
      final saved = await save(tester);
      expect(saved.body, '${standard.body.trim()}\nThank you');
      expect(saved.header, standard.header.trim());
      expect(saved.footer, standard.footer.trim());
    });

    testWidgets('a changed document keeps the strip of page 2 of the standard', (tester) async {
      final statement = defaultBandsForDoc('statement', englishL10n);
      expect(statement.continuation, isNotEmpty);
      await pump(tester);
      await open(tester, 'statement');
      await type(tester, _footer, 'Thank you');
      expect((await save(tester)).statement.continuation, statement.continuation);
    });

    testWidgets('no band of the designer is called empty', (tester) async {
      await pump(tester, markup: false);
      expect(find.text(englishL10n.reportDesignEmpty, skipOffstage: false), findsNothing);
    });

    testWidgets('a band that is empty on purpose is', (tester) async {
      await pump(tester, template: const InvoicePdfTemplate(body: 'Mine'), markup: false);
      expect(find.text(englishL10n.reportDesignEmpty, skipOffstage: false), findsNWidgets(2));
    });

    testWidgets('opening, looking around and leaving asks nothing; saving stores nothing', (tester) async {
      await pump(tester);
      await tap(tester, _header);
      await open(tester, 'statement');
      await tap(tester, _french);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byKey(_discard), findsNothing);
      await openEditor(tester);
      expect((await save(tester)).toJson(), InvoicePdfTemplate.empty.toJson());
    });

    testWidgets('typing the standard again stores nothing', (tester) async {
      await pump(tester);
      final before = band(tester, _footer);
      await type(tester, _footer, 'Other');
      await type(tester, _footer, '$before\n');
      expect(notice(tester), englishL10n.reportDesignNoticeStandard);
      expect((await save(tester)).toJson(), InvoicePdfTemplate.empty.toJson());
    });

    testWidgets('undo back to the standard is no design of its own', (tester) async {
      await pump(tester);
      await type(tester, _footer, 'Other');
      await tap(tester, _undo);
      expect(bands(tester), texts(standard));
      expect(notice(tester), englishL10n.reportDesignNoticeStandard);
      await tap(tester, _reset);
      expect(find.byKey(_confirm), findsNothing, reason: 'there is none to replace');
      expect((await save(tester)).toJson(), InvoicePdfTemplate.empty.toJson());
    });

    testWidgets('a design file that says the standard is stored as nothing', (tester) async {
      await pump(tester);
      picked = buildReportDesignFile(
          kind: reportKindById('invoice')!,
          language: '',
          workspaceName: 'Test Space',
          bands: standard,
          exportedAt: DateTime.utc(2026, 12, 24));
      await tap(tester, const ValueKey('report-design-import'));
      expect(find.byKey(_confirm), findsNothing);
      expect((await save(tester)).toJson(), InvoicePdfTemplate.empty.toJson());
    });

    testWidgets('bands emptied by hand say what prints instead', (tester) async {
      await pump(tester);
      for (final key in [_header, _body, _footer]) {
        await type(tester, key, '');
      }
      expect(notice(tester), englishL10n.reportDesignNoticeEmptied);
      expect((await save(tester)).hasBands, isFalse);
    });
  });

  testWidgets('reset takes the own design away, its strip of page 2 included, after a question', (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(header: '# Mine', continuation: 'Strip'));
    expect(bands(tester), ['# Mine', '', '']);
    expect(notice(tester), '');
    await tap(tester, _reset);
    await tap(tester, _confirm);
    expect(bands(tester), texts(standard));
    expect(notice(tester), englishL10n.reportDesignNoticeStandard);
    expect((await save(tester)).hasBands, isFalse);
  });

  group('a language', () {
    testWidgets('without a design of its own opens on the base design with its strip, and stores nothing', (tester) async {
      await pump(tester, template: const InvoicePdfTemplate(header: '# Base', continuation: 'Strip'));
      await tap(tester, _french);
      expect(bands(tester), ['# Base', '', '']);
      expect(notice(tester), englishL10n.reportDesignNoticeLanguage);
      expect(find.byKey(_frenchOwn), findsNothing);
      await tap(tester, _reset);
      expect(find.byKey(_confirm), findsNothing);
      await type(tester, _body, 'Merci');
      expect(find.byKey(_frenchOwn), findsOneWidget);
      final french = (await save(tester)).translations['fr']!;
      expect((french.header, french.body, french.continuation), ('# Base', 'Merci', 'Strip'));
    });

    testWidgets('shows the standard in its own words when the base has none', (tester) async {
      await pump(tester);
      await tap(tester, _french);
      expect(bands(tester), texts(defaultBandsForDoc('invoice', l10nForLanguage('fr'))));
      expect(notice(tester), englishL10n.reportDesignNoticeLanguage);
    });

    testWidgets('nobody changed follows a change of the default language', (tester) async {
      await pump(tester);
      await tap(tester, _french);
      await tap(tester, const ValueKey('invoice-template-lang-default'));
      await type(tester, _header, '# New');
      await tap(tester, _french);
      expect(band(tester, _header), '# New');
      final saved = await save(tester);
      expect(saved.translations['fr']?.hasBands ?? false, isFalse);
      expect(saved.forLocale('fr').header, '# New');
    });
  });

  testWidgets('the standard letter says that it prints; the first change replaces it', (tester) async {
    await pump(tester, letter: true);
    expect(notice(tester), englishL10n.reportDesignNoticeLetter);
    await type(tester, _footer, 'Thank you');
    expect(notice(tester), '');
    expect((await save(tester)).footer, 'Thank you');
  });

  testWidgets('a layout of its own stays, and the page says that it prints', (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(layouts: {'invoice': _layout}));
    expect(notice(tester), englishL10n.reportDesignNoticeLayout);
    await tap(tester, _reset);
    expect(find.byKey(_confirm), findsNothing);
    final saved = await save(tester);
    expect(saved.layouts, {'invoice': _layout});
    expect(saved.hasBands, isFalse);
  });

  testWidgets('a proforma without a design of its own shows the one of the invoice', (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(header: '# Mine'));
    await open(tester, 'proforma');
    expect(bands(tester), ['# Mine', '', '']);
    expect(notice(tester), englishL10n.reportDesignNoticeInvoice);
    expect((await save(tester)).proforma.hasBands, isFalse);
  });
}
