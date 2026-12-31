// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Save writes what was changed on the page over what is stored now: two people who save keep each other's work, a design
// somebody picked is stored although it says what the standard says, and a save that fails leaves the draft open.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/features/money/application/save_designs.dart';
import 'package:deskilo/features/money/application/save_invoice_look.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/printed_design.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart' show defaultBandsForDoc;
import 'package:deskilo/features/money/presentation/screens/report_editor_screen.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show WorkspaceFeature, currentWorkspaceProvider;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show activeWorkspaceIdProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices;
import '../../helpers/screens/report_designer.dart' show openEditor, pickPreset;

const _header = ValueKey('invoice-template-header');
const _editor = ValueKey('report-editor-page');
const _theirs = InvoicePdfTemplate(header: 'Facture');

/// Designs whose reads can fail.
class _Designs extends DemoReportTemplates {
  _Designs(super._m);

  /// Whether the next reads fail.
  bool silent = false;

  /// How often something was stored.
  int writes = 0;

  /// The designs of a second business.
  InvoicePdfTemplate second = const InvoicePdfTemplate(header: 'Second');

  @override
  Future<InvoicePdfTemplate> fetchInvoicePdfTemplate(String workspaceId) async {
    if (silent) throw StateError('no answer');
    return workspaceId == 'ws-2' ? second : await super.fetchInvoicePdfTemplate(workspaceId);
  }

  @override
  Future<void> setInvoicePdfTemplate(String workspaceId, InvoicePdfTemplate template) async {
    writes++;
    if (workspaceId == 'ws-2') {
      second = template;
      return;
    }
    return super.setInvoicePdfTemplate(workspaceId, template);
  }
}

/// A business whose designs are [_Designs].
class _Money extends DemoMoney {
  late final _designs = _Designs(this);

  @override
  _Designs get reportTemplates => _designs;
}

void main() {
  late _Money money;

  /// Shows the bands of the open editor as markup.
  Future<void> showMarkup(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.code).first);
    await tester.pumpAndSettle();
  }

  /// Opens the editor on the markup of its bands, for a business whose designs are [template].
  Future<void> pump(WidgetTester tester,
      {InvoicePdfTemplate template = InvoicePdfTemplate.empty, bool letter = false}) async {
    money = _Money()..pdfTemplate = template;
    await pumpInvoices(tester,
        money: money,
        workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {'reportLayouts': true, 'letterStandard': letter}));
    await openEditor(tester);
    await showMarkup(tester);
  }

  /// Brings the widget named [key] into view and taps it.
  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  /// The field of the header band.
  Finder header() => find.descendant(of: find.byKey(_header), matching: find.byType(EditableText));

  /// Writes [text] into the header band.
  Future<void> type(WidgetTester tester, String text) async {
    await tester.ensureVisible(header());
    await tester.enterText(header(), text);
    await tester.pumpAndSettle();
  }

  /// Another person stores [change] while the page is open, and the page hears of it.
  Future<void> somebodyElse(WidgetTester tester, DesignChange change) async {
    money.pdfTemplate = change(money.pdfTemplate);
    ProviderScope.containerOf(tester.element(find.byKey(_editor)), listen: false).invalidate(invoicePdfTemplateProvider);
    await tester.pumpAndSettle();
  }

  /// What prints the invoice of [template] for a business with the standard letter.
  PrintedDesign printed(InvoicePdfTemplate template) => printedDesignOf(template, 'invoice',
      language: 'en',
      features: {WorkspaceFeature.reportLayouts, WorkspaceFeature.letterStandard},
      countryCode: 'FR',
      l10n: englishL10n);

  testWidgets('two people change two documents: both changes are stored', (tester) async {
    await pump(tester);
    // looked at, not changed
    await tap(tester, 'invoice-template-lang-fr');
    await tap(tester, 'invoice-template-lang-default');
    await tap(tester, 'invoice-template-doc-quote');
    await type(tester, 'My quote');
    await somebodyElse(tester, (stored) => stored.withTranslation('fr', _theirs));
    await tap(tester, 'invoice-template-save');

    expect(money.pdfTemplate.docBands('quote')!.header, 'My quote');
    expect(money.pdfTemplate.translations['fr']!.header, 'Facture');
    expect(money.pdfTemplate.hasBands, isFalse);
  });

  testWidgets('two people change the same document: the second is asked, and nothing else is lost', (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(header: 'Before', texts: {'a': '1', 'b': '2'}));
    await type(tester, 'Mine');
    // this page does not hear of it
    money.pdfTemplate = money.pdfTemplate.copyWith(
        invoice: const ReportBands(header: 'Theirs'), statement: const ReportBands(body: 'S'), texts: {'a': '9'});
    await tap(tester, 'invoice-template-save');
    expect(money.pdfTemplate.header, 'Theirs');
    await tap(tester, 'design-moved-mine-design::invoice');
    await tap(tester, 'design-moved-submit');

    expect(money.pdfTemplate.header, 'Mine');
    expect(money.pdfTemplate.statement.body, 'S');
    expect(money.pdfTemplate.texts, {'a': '9'});
  });

  testWidgets('a design is compared with what stands in its place now', (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(header: 'Old'));
    await tap(tester, 'invoice-template-lang-fr');
    await type(tester, 'New');
    await somebodyElse(tester, (stored) => stored.copyWith(invoice: const ReportBands(header: 'New')));
    await tap(tester, 'invoice-template-save');

    expect(money.pdfTemplate.translations['fr']?.hasBands ?? false, isFalse, reason: 'it follows the default language');
  });

  testWidgets('a picked design is stored although it says what the standard says, as long as the letter would print',
      (tester) async {
    await pump(tester, letter: true);
    expect(printed(money.pdfTemplate), isA<LayoutDesign>());
    await pickPreset(tester, 'classic');
    await tap(tester, 'invoice-template-save');
    expect(money.pdfTemplate.header.trim(), defaultBandsForDoc('invoice', englishL10n).header.trim());
    expect(printed(money.pdfTemplate), isA<BandDesign>());

    // opened again, a letter typed and taken back: it is still the picked one
    await openEditor(tester);
    await showMarkup(tester);
    final stored = tester.widget<EditableText>(header()).controller.text;
    await type(tester, '$stored!');
    await type(tester, stored);
    await tap(tester, 'invoice-template-save');
    expect(printed(money.pdfTemplate), isA<BandDesign>());
  });

  testWidgets('without the letter, the picked standard goes on following the standard', (tester) async {
    await pump(tester);
    await pickPreset(tester, 'classic');
    await tap(tester, 'invoice-template-save');
    expect(money.pdfTemplate.hasBands, isFalse);
  });

  testWidgets('opened, typed back and saved without a change: the letter goes on printing', (tester) async {
    await pump(tester, letter: true);
    final shown = tester.widget<EditableText>(header()).controller.text;
    await type(tester, '$shown!');
    await type(tester, shown);
    await tap(tester, 'invoice-template-save');
    expect(find.byKey(_editor), findsNothing);
    expect(money.reportTemplates.writes, 0);
    expect(printed(money.pdfTemplate), isA<LayoutDesign>());
  });

  testWidgets('designs that cannot be read again: nothing is written, the person is told, the draft stays',
      (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(header: 'Before'));
    await type(tester, 'Mine');
    money.reportTemplates.silent = true;
    await somebodyElse(tester, (stored) => stored.copyWith(statement: const ReportBands(body: 'S')));
    await tap(tester, 'invoice-template-save');

    expect(money.reportTemplates.writes, 0);
    expect(find.text(englishL10n.reportDesignNotSaved), findsOneWidget);
    expect(tester.widget<EditableText>(header()).controller.text, 'Mine');

    money.reportTemplates.silent = false;
    await tap(tester, 'invoice-template-save');
    expect(money.pdfTemplate.header, 'Mine');
    expect(money.pdfTemplate.statement.body, 'S');
  });

  testWidgets('a design that cannot print is not stored, nor anything else of that save, and the page goes to it',
      (tester) async {
    await pump(tester);
    await type(tester, '{{ number | nosuchfilter }}');
    await tap(tester, 'invoice-template-doc-statement');
    await type(tester, 'Mine');
    await tap(tester, 'invoice-template-save');

    expect(money.reportTemplates.writes, 0);
    expect(find.textContaining('cannot be printed'), findsOneWidget);
    expect(tester.widget<EditableText>(header()).controller.text, '{{ number | nosuchfilter }}');

    await type(tester, '# Repaired');
    await tap(tester, 'invoice-template-save');
    expect(money.pdfTemplate.header, '# Repaired');
    expect(money.pdfTemplate.statement.header, 'Mine');
  });

  testWidgets('a broken design that was stored before and not changed blocks no save', (tester) async {
    await pump(tester, template: const InvoicePdfTemplate(header: '{{ number | nosuchfilter }}'));
    await tap(tester, 'invoice-template-doc-statement');
    await type(tester, 'Mine');
    await tap(tester, 'invoice-template-save');
    expect(money.pdfTemplate.statement.header, 'Mine');
    expect(money.pdfTemplate.header, '{{ number | nosuchfilter }}');
  });

  testWidgets('another business is selected while a draft is open: its designs are shown, and nothing of the first is '
      'saved into it', (tester) async {
    // the page alone: what the rest of the app shows after the change is not asked here
    money = _Money()..pdfTemplate = const InvoicePdfTemplate(header: 'First');
    final workspace = FakeWorkspaceRepository.withWorkspace();
    workspace.workspaces.add(workspace.workspaces.single.copyWith(id: 'ws-2', name: 'Second'));
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, money: money),
      child: MaterialApp(
        navigatorKey: navigator,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(),
      ),
    ));
    unawaited(navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => const ReportEditorScreen())));
    await tester.pumpAndSettle();
    await showMarkup(tester);
    await type(tester, 'Draft of the first');
    final container = ProviderScope.containerOf(tester.element(find.byKey(_editor)), listen: false);
    await container.read(activeWorkspaceIdProvider.notifier).select('ws-2');
    await tester.pumpAndSettle();
    await showMarkup(tester);
    expect(container.read(currentWorkspaceProvider).value!.id, 'ws-2');
    expect(tester.widget<EditableText>(header()).controller.text, 'Second');

    await tap(tester, 'invoice-template-doc-statement');
    await type(tester, 'Statement of the second');
    await tap(tester, 'invoice-template-save');
    expect(money.reportTemplates.second.header, 'Second');
    expect(money.reportTemplates.second.statement.header, 'Statement of the second');
    expect(money.pdfTemplate.header, 'First');
  });

  test('the look of the invoice goes over what is stored now', () async {
    money = _Money()..pdfTemplate = const InvoicePdfTemplate(header: 'Old', statement: ReportBands(body: 'S'));
    await SaveInvoiceLook(SaveDesigns(money.reportTemplates))
        .apply('ws-1', const ReportBands(header: 'Look'), opened: const InvoicePdfTemplate(header: 'Old'));
    expect(money.pdfTemplate.header, 'Look');
    expect(money.pdfTemplate.statement.body, 'S');
  });

  test('a change that changes nothing writes nothing', () async {
    money = _Money();
    await SaveDesigns(money.reportTemplates)(
        'ws-1', DesignEdit(opened: money.pdfTemplate, parts: {SaveInvoiceLook.invoice}, change: (stored) => stored));
    expect(money.reportTemplates.writes, 0);
  });
}
