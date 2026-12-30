// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two people change the printed documents of one business at the same time. Different documents both stand; for the same
// one the second person is asked, keeps the draft until the question is answered, and loses nothing whichever way it is.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/failure/moved_value.dart';
import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/features/money/application/save_designs.dart';
import 'package:deskilo/features/money/domain/address_window.dart';
import 'package:deskilo/features/money/domain/design_part.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/widgets/design_moved_question.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices;
import '../../helpers/screens/report_designer.dart' show openEditor;

const _editor = ValueKey('report-editor-page');
const _invoice = DesignPart.document('', 'invoice');
const _reminder = DesignPart.document('', 'r1');
const _question = 'design-moved-submit';
const _layout = '<page><text>Theirs</text></page>';

void main() {
  late DemoMoney money;

  /// Opens the designer on the markup of the bands, for a business whose designs are [template].
  Future<void> open(WidgetTester tester, InvoicePdfTemplate template) async {
    money = DemoMoney()..pdfTemplate = template;
    await pumpInvoices(tester,
        money: money, workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'reportLayouts': true, 'letterStandard': false}));
    await openEditor(tester);
    await tester.tap(find.byIcon(Icons.code).first);
    await tester.pumpAndSettle();
  }

  /// Brings the widget named [key] into view and taps it.
  Future<void> tap(WidgetTester tester, String key) async {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }

  /// The field of the [band] on the page.
  Finder field(String band) =>
      find.descendant(of: find.byKey(ValueKey('invoice-template-$band')), matching: find.byType(EditableText));

  /// What the [band] says on the page.
  String said(WidgetTester tester, String band) => tester.widget<EditableText>(field(band)).controller.text;

  /// Writes [text] into the [band].
  Future<void> type(WidgetTester tester, String band, String text) async {
    await tester.ensureVisible(field(band));
    await tester.enterText(field(band), text);
    await tester.pumpAndSettle();
  }

  /// A second client over the same store saves [change] to [part] of the designs it was [shown], as this app does.
  Future<void> secondClient(InvoicePdfTemplate shown, DesignPart part, DesignChange change) async {
    final second = ProviderContainer(overrides: standardTestOverrides(money: money));
    addTearDown(second.dispose);
    await second.read(saveDesignsProvider)('ws-1', DesignEdit(opened: shown, parts: {part}, change: change));
  }

  const before = InvoicePdfTemplate(header: 'Before', footer: 'Foot');

  testWidgets('one changes the footer of the invoice, the other the layout of the reminder: both stand', (tester) async {
    await open(tester, before);
    await type(tester, 'footer', 'My foot');
    await secondClient(before, _reminder, (d) => _reminder.put(d, {'layout': _layout}));
    await tap(tester, 'invoice-template-save');

    expect(find.byKey(_editor), findsNothing, reason: 'nothing to ask about');
    expect(money.pdfTemplate.footer, 'My foot');
    expect(_reminder.of(money.pdfTemplate), {'layout': _layout});
  });

  group('both change the invoice', () {
    /// This page and the second client both changed the invoice, and this page saves.
    Future<void> collide(WidgetTester tester) async {
      await open(tester, before);
      await type(tester, 'header', 'Mine');
      await secondClient(before, _invoice, (d) => d.copyWith(invoice: const ReportBands(header: 'Theirs', footer: 'Foot')));
      money.designNotes[_invoice.id] = (at: DateTime.utc(2026, 12, 24, 10), by: 'Ada');
      await tap(tester, 'invoice-template-save');
      expect(find.byKey(const ValueKey(_question)), findsOneWidget);
      expect(money.pdfTemplate.header, 'Theirs', reason: 'nothing is saved before the answer');
    }

    testWidgets('the second is asked, with the name of the other; mine goes over it', (tester) async {
      await collide(tester);
      expect(find.textContaining('Ada'), findsOneWidget);
      await tap(tester, 'design-moved-mine-design::invoice');
      await tap(tester, _question);
      expect(find.byKey(_editor), findsNothing);
      expect(money.pdfTemplate.header, 'Mine');
      expect(money.pdfTemplate.footer, 'Foot');
    });

    testWidgets('theirs comes onto the page as a step that undo takes back, and can then be saved over it', (tester) async {
      await collide(tester);
      await tap(tester, 'design-moved-theirs-design::invoice');
      await tap(tester, _question);
      expect(money.pdfTemplate.header, 'Theirs');
      expect(said(tester, 'header'), 'Theirs');

      await tap(tester, 'report-designer-undo');
      expect(said(tester, 'header'), 'Mine', reason: 'nothing of the draft is lost');
      await tap(tester, 'invoice-template-save');
      expect(find.byKey(const ValueKey(_question)), findsNothing, reason: 'the other version was seen');
      expect(money.pdfTemplate.header, 'Mine');
    });

    testWidgets('the question asks for an answer, shows the other version, and closing it changes nothing', (tester) async {
      await collide(tester);
      await tap(tester, _question);
      expect(find.text(englishL10n.designMovedChoose), findsOneWidget);
      await tap(tester, 'design-moved-look-design::invoice');
      expect(find.textContaining('Theirs'), findsWidgets);
      Navigator.of(tester.element(find.textContaining('Theirs').last)).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey(_question)), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const ValueKey(_question)))).pop();
      await tester.pumpAndSettle();

      expect(said(tester, 'header'), 'Mine');
      expect(money.pdfTemplate.header, 'Theirs');
      await tap(tester, 'invoice-template-save');
      expect(find.byKey(const ValueKey(_question)), findsOneWidget, reason: 'it was not answered yet');
    });

    testWidgets('changed again while the question is open: asked again', (tester) async {
      await collide(tester);
      await secondClient(money.pdfTemplate, _invoice, (d) => d.copyWith(invoice: const ReportBands(header: 'Third')));
      await tap(tester, 'design-moved-mine-design::invoice');
      await tap(tester, _question);
      expect(find.byKey(const ValueKey(_question)), findsOneWidget);
      expect(money.pdfTemplate.header, 'Third');
      await tap(tester, 'design-moved-mine-design::invoice');
      await tap(tester, _question);
      expect(money.pdfTemplate.header, 'Mine');
    });
  });

  testWidgets('theirs for one document: the other changed one is saved with it', (tester) async {
    await open(tester, before);
    await type(tester, 'header', 'Mine');
    await tap(tester, 'invoice-template-doc-statement');
    await type(tester, 'header', 'My statement');
    await secondClient(before, _invoice, (d) => d.copyWith(invoice: const ReportBands(header: 'Theirs')));
    await tap(tester, 'invoice-template-save');
    await tap(tester, 'design-moved-theirs-design::invoice');
    await tap(tester, _question);
    expect(money.pdfTemplate.header, 'Theirs');
    expect(money.pdfTemplate.statement.header, 'My statement');
    expect(find.text(englishL10n.designMovedTaken), findsOneWidget);
  });

  testWidgets('an app of the last release saves in between: the change is noticed, without a name', (tester) async {
    await open(tester, before);
    await type(tester, 'header', 'Mine');
    await money.reportTemplates.setInvoicePdfTemplate('ws-1', before.copyWith(invoice: const ReportBands(header: 'Older')));
    await tap(tester, 'invoice-template-save');
    expect(find.text(englishL10n.designMovedUnknown), findsOneWidget);
    expect(money.pdfTemplate.header, 'Older');
  });

  testWidgets('a text of the business both changed is asked about by its key, with what the other wrote', (tester) async {
    const texts = InvoicePdfTemplate(texts: {'greeting': 'Hello', 'bye': 'Bye'});
    const greeting = DesignPart.text('', 'greeting');
    money = DemoMoney()..pdfTemplate = texts;
    await money.reportTemplates.setInvoicePdfTemplate('ws-1', greeting.put(texts, 'Theirs'));
    final moved = await movedDesignsOf(() => SaveDesigns(money.reportTemplates)(
        'ws-1', DesignEdit(opened: texts, parts: {greeting}, change: (d) => greeting.put(d, 'Mine'))));
    expect(moved.map((m) => (m.part, m.value.now)), [(greeting, 'Theirs')]);
  });

  testWidgets('theirs for a text: it stands on the page, and the text only this page changed is saved', (tester) async {
    const texts = InvoicePdfTemplate(texts: {'greeting': 'Hello', 'bye': 'Bye'});
    await open(tester, texts);
    await tap(tester, 'report-texts-expand');
    Finder text(String key) => find.descendant(of: find.byKey(ValueKey('report-text-$key')), matching: find.byType(EditableText));
    for (final key in ['greeting', 'bye']) {
      await tester.ensureVisible(text(key));
      await tester.enterText(text(key), 'My $key');
    }
    const greeting = DesignPart.text('', 'greeting');
    await secondClient(texts, greeting, (d) => greeting.put(d, 'Theirs'));
    await tap(tester, 'invoice-template-save');
    expect(find.textContaining('Theirs'), findsOneWidget, reason: 'the question says what the other wrote');
    expect(find.text(englishL10n.designMovedText('greeting')), findsOneWidget);
    await tap(tester, 'design-moved-theirs-text::greeting');
    await tap(tester, _question);
    expect(money.pdfTemplate.texts, {'greeting': 'Theirs', 'bye': 'My bye'});
    expect(find.text(englishL10n.designMovedTakenText), findsOneWidget, reason: 'a text has no undo');
    await tap(tester, 'report-texts-expand');
    expect(tester.widget<EditableText>(text('greeting')).controller.text, 'Theirs');
  });

  for (final locale in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('$locale: the question fits a phone of 360 with text of double size', (tester) async {
      await pumpApp(
        tester,
        Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => askAboutMovedDesigns(
                context,
                [
                  (
                    part: const DesignPart.document('fr', 'invoice'),
                    value: MovedValue(column: 'design:fr:invoice', now: null, changedAt: DateTime.utc(2026, 12, 24, 10), changedBy: 'Ada Lovelace-Byron'),
                  ),
                  (
                    part: const DesignPart.text('', 'greeting'),
                    value: const MovedValue(column: 'text::greeting', now: 'A longer text that somebody else wrote for all documents'),
                  ),
                  (
                    part: const DesignPart.addressWindow(),
                    value: MovedValue(column: 'address_window', now: addressWindowWire(AddressWindow.right)),
                  ),
                ],
                look: (_, _) async {},
              ),
              child: const Text('ask'),
            ),
          ),
        ),
        overrides: standardTestOverrides(money: DemoMoney()),
        locale: Locale(locale),
        size: const Size(360, 780),
        textScale: 2,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('ask'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ada Lovelace-Byron'), findsOneWidget);
      for (final part in ['design:fr:invoice', 'text::greeting', 'address_window']) {
        await tap(tester, 'design-moved-mine-$part');
        expect(tester.takeException(), isNull);
      }
      await tap(tester, _question);
      expect(find.text('ask').hitTestable(), findsOneWidget, reason: 'answered');
    });
  }
}
