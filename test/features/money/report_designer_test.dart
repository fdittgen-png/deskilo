// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #822 — the report editor as a full-screen designer: the page with
// undo / redo, in-place editing in the element's own typography, the
// insert palette, the searchable field picker, drag to reorder, move
// to another band, image size and alignment, guards before replacing
// or leaving, the engine's error spelled out, and the three structural
// documents listed.
import 'dart:convert' show base64Decode;

import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/presentation/report_edit_history.dart';
import 'package:deskilo/features/money/presentation/widgets/report_band_words.dart';
import 'package:deskilo/features/money/presentation/widgets/report_page_style.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import '../../helpers/screens/invoices.dart' show pumpInvoices, seededMoney;
import '../../helpers/screens/report_designer.dart' show openEditor, pickPreset;

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQ'
    'DwAEhQGAhKmMIQAAAABJRU5ErkJggg==');


Future<void> reset(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('invoice-template-reset')));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('invoice-template-reset')));
  await tester.pumpAndSettle();
}

Future<String> markupOf(WidgetTester tester, String band) async {
  // #880 — the column may be taller than the viewport now.
  await tester.ensureVisible(find.text('Markup'));
  await tester.tap(find.text('Markup'));
  await tester.pumpAndSettle();
  final text = tester
      .widget<TextField>(find.descendant(of: find.byKey(ValueKey('invoice-template-$band')), matching: find.byType(TextField), matchRoot: true))
      .controller!
      .text;
  await tester.ensureVisible(find.text('Visual'));
  await tester.tap(find.text('Visual'));
  await tester.pumpAndSettle();
  return text;
}

Finder _keyPrefix(String prefix) => find.byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith(prefix);
    });

/// A placeholder no band can fill.
const _fault = '{{ number | nosuchfilter }}';

void main() {
  group('image markup (#822)', () {
    test('![name|size|align] parses and round-trips; a bare name stays '
        'medium-left and serializes as itself', () {
      final image = ReportImage.parse('logo|l|center');
      expect(image.name, 'logo');
      expect(image.size, ReportImageSize.large);
      expect(image.align, ReportImageAlign.center);
      expect(image.markup, 'logo|l|center');
      expect(ReportImage.parse('logo').markup, 'logo');
      // Order-free, case-free, unknown words ignored.
      final odd = ReportImage.parse('stamp|RIGHT|s|whatever');
      expect(odd.size, ReportImageSize.small);
      expect(odd.align, ReportImageAlign.right);
      final block = parseReportMarkup('![logo|m|right]').single as ReportImage;
      expect(block.align, ReportImageAlign.right);
      expect(reportImageAlignment(block.align), Alignment.centerRight);
    });

    test('a broken band names itself and the placeholder at fault; a sound '
        'one reports nothing', () {
      const broken =
          ReportBands(header: '# ok', footer: '{{ number | nosuchfilter }}');
      final why = reportBandsError(bands: broken, data: const {'voided': false});
      expect(why, isNotNull);
      expect(why!.band, ReportBandPart.footer);
      expect(why.refusal.place, '{{ number | nosuchfilter }}');
      expect(
          reportBandsError(
              bands: const ReportBands(header: '# {{ number }}'),
              data: const {'number': '1'}),
          isNull);
    });

    test('a broken strip of page 2 names itself too', () {
      const broken = ReportBands(header: '# ok', continuation: '{{ number | nosuchfilter }}');
      expect(reportBandsError(bands: broken, data: const {})?.band, ReportBandPart.continuation);
    });

    test('a field without a value is no mistake, and what cannot print always has a reason', () {
      const sound = ReportBands(body: '{% if number contains "A" %}x{% endif %}');
      expect(renderReportBands(bands: sound, data: const {}), isNotNull);
      expect(reportBandsError(bands: sound, data: const {}), isNull);
      const broken = ReportBands(body: '{{ total | times: 2 }}');
      expect(renderReportBands(bands: broken, data: const {}), isNull);
      expect(reportBandsError(bands: broken, data: const {})?.band, ReportBandPart.body);
    });

    test('a mistake is told with its band and the placeholder at fault, in each language', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final l10n = lookupAppLocalizations(locale);
        final names = {for (final band in ReportBandPart.values) band: reportBandName(band, l10n)};
        expect(names.values.toSet(), hasLength(4), reason: '$locale');
        for (final MapEntry(key: band, value: name) in names.entries) {
          final fault = reportBandsError(
            bands: switch (band) {
              ReportBandPart.header => const ReportBands(header: _fault),
              ReportBandPart.body => const ReportBands(body: _fault),
              ReportBandPart.footer => const ReportBands(footer: _fault),
              ReportBandPart.continuation => const ReportBands(header: '# ok', continuation: _fault),
            },
            data: const {},
          )!;
          expect(fault.band, band);
          final text = reportBandFaultText(fault, l10n);
          expect(text, allOf(startsWith(name), contains(_fault)), reason: '$locale');
          expect(text, isNot(contains(band.name)), reason: '$locale');
        }
      }
    });
  });

  group('edit history (#822)', () {
    test('typing coalesces into one step, a structural change is its own, '
        'undo and redo walk the stack, a redo tail dies on a new push', () {
      final t0 = DateTime.utc(2026, 9, 2, 10);
      final h = ReportEditHistory(const ReportDraft())
        ..push(const ReportDraft(bands: ReportBands(header: 'a')), at: t0)
        ..push(const ReportDraft(bands: ReportBands(header: 'ab')),
          at: t0.add(const Duration(milliseconds: 200)))
        ..push(const ReportDraft(bands: ReportBands(header: 'abc')),
          at: t0.add(const Duration(milliseconds: 400)));
      expect(h.length, 2, reason: 'three keystrokes, one step');
      h.push(const ReportDraft(bands: ReportBands(header: 'PRESET')),
          at: t0.add(const Duration(milliseconds: 500)), step: true);
      expect(h.length, 3);
      expect(h.undo().bands.header, 'abc');
      expect(h.undo().bands.header, '');
      expect(h.canUndo, isFalse);
      expect(h.redo().bands.header, 'abc');
      h.push(const ReportDraft(bands: ReportBands(header: 'new')),
          at: t0.add(const Duration(seconds: 5)));
      expect(h.canRedo, isFalse);
      expect(h.current.bands.header, 'new');
      // Unchanged bands push nothing.
      h.push(const ReportDraft(bands: ReportBands(header: 'new')),
          at: t0.add(const Duration(seconds: 9)));
      expect(h.length, 3);
    });
  });

  testWidgets('the editor opens as a PAGE in Visual mode with undo / redo '
      'in the toolbar; a preset is a step undo takes back', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    expect(find.byKey(const ValueKey('report-designer-page')), findsOneWidget);
    IconButton undo() => tester
        .widget<IconButton>(find.byKey(const ValueKey('report-designer-undo')));
    expect(undo().onPressed, isNull);
    // the letterhead stands alone in the header, the number in the body
    expect(await markupOf(tester, 'header'), contains('{{ workspace }}'));
    final standard = await markupOf(tester, 'body');
    expect(standard, contains('{{ number }}'));

    await pickPreset(tester, 'simple');
    expect(undo().onPressed, isNotNull);
    final simple = await markupOf(tester, 'body');
    expect(simple, isNot(standard));

    await tester.tap(find.byKey(const ValueKey('report-designer-undo')));
    await tester.pumpAndSettle();
    expect(await markupOf(tester, 'body'), standard);
    await tester.tap(find.byKey(const ValueKey('report-designer-redo')));
    await tester.pumpAndSettle();
    expect(await markupOf(tester, 'body'), simple);
    // The page counts its pages.
    expect(find.byKey(const ValueKey('report-designer-pages')), findsOneWidget);
  });

  testWidgets('on a phone the bar folds undo and redo away so the title '
      'can be read', (tester) async {
    // #1056 — back + undo + redo + a labelled Save left a 393dp phone
    // about 115dp for a title wanting 110, so "Report editor" ellipsed to
    // "Rep…": the one word telling you where you are was the one that
    // went. Below the breakpoint the two history buttons fold into an
    // overflow menu; Save stays a labelled button.
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);

    // pumpInvoices pins the surface at 800x1400, so narrow it AFTER the
    // editor is open — which is also the honest sequence: a phone rotating
    // to portrait, or a desktop window dragged narrow, must fold too.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('report-designer-undo')), findsNothing);
    expect(find.byKey(const ValueKey('report-designer-redo')), findsNothing);
    expect(find.byKey(const ValueKey('report-designer-history-menu')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('invoice-template-save')), findsOneWidget,
        reason: 'Save is the reason the screen exists; it never folds away');

    // Folded away is not taken away: both are still reachable, and both
    // still know whether they have anything to undo.
    await tester.tap(
        find.byKey(const ValueKey('report-designer-history-menu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-designer-undo-item')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('report-designer-redo-item')),
        findsOneWidget);
    expect(
      tester
          .widget<ListTile>(
              find.byKey(const ValueKey('report-designer-undo-item')))
          .enabled,
      isFalse,
      reason: 'nothing has been edited yet, so Undo is offered but inert',
    );
  });

  testWidgets('Reset and Templates ask before replacing a design of its own '
      '— and not before the standard one', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    await reset(tester);
    expect(find.byKey(const ValueKey('report-designer-replace-confirm')),
        findsNothing);
    await pickPreset(tester, 'verbose');
    expect(find.byKey(const ValueKey('report-designer-replace-confirm')),
        findsNothing);
    // A reset over a design of its own asks.
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-reset')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('invoice-template-reset')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-designer-replace-confirm')),
        findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('invoice-template-presets')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('invoice-template-preset-simple')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-designer-replace-confirm')),
        findsOneWidget);
    await tester
        .tap(find.byKey(const ValueKey('report-designer-replace-confirm')));
    await tester.pumpAndSettle();
    expect(await markupOf(tester, 'header'), contains('{{ workspace }}'));
  });

  testWidgets('an element is edited in its OWN typography; the insert '
      'palette adds a typed element below; the field picker finds a '
      'field by name and inserts it at the cursor', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    await reset(tester);
    // Line 0 of the facture layout is the title.
    await tester.ensureVisible(
        find.byKey(const ValueKey('visual-header-line-0')));
    await tester.tap(find.byKey(const ValueKey('visual-header-line-0')));
    await tester.pumpAndSettle();
    final field = tester
        .widget<TextField>(find.descendant(of: find.byKey(const ValueKey('visual-header-field-0')), matching: find.byType(TextField), matchRoot: true));
    expect(field.style?.fontSize, ReportPage.heading.fontSize);
    expect(field.style?.fontFamily, ReportPage.fontFamily);

    await tester.tap(find.byKey(const ValueKey('visual-header-insert-0')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('visual-header-insert-0-section')));
    await tester.pumpAndSettle();
    // The new element is selected, a section, right below.
    expect(find.byKey(const ValueKey('visual-header-field-1')), findsOneWidget);
    await tester.enterText(
        find.byKey(const ValueKey('visual-header-field-1')), 'Billed to ');
    await tester.tap(find.byKey(const ValueKey('visual-header-fields-1')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('report-fields-search')), 'memb');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-field-number')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('report-field-member')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('visual-header-done-1')));
    await tester.pumpAndSettle();
    expect(await markupOf(tester, 'header'), contains('## Billed to {{ member }}'));
  });

  testWidgets('an element moves to another band from its menu, and a '
      'long-press drag reorders lines', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    // The agreement is a flat letter — no column fences in the way.
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-doc-agreement')));
    await tester
        .tap(find.byKey(const ValueKey('invoice-template-doc-agreement')));
    await tester.pumpAndSettle();
    await reset(tester);
    final before = await markupOf(tester, 'header');
    final lines = before.split('\n');
    expect(lines.length, greaterThan(1));

    // Move line 0 (the title) to the footer.
    await tester.ensureVisible(
        find.byKey(const ValueKey('visual-header-line-0')));
    await tester.tap(find.byKey(const ValueKey('visual-header-line-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('visual-header-moveto-0')));
    await tester.pumpAndSettle();
    await tester
        .tap(find.byKey(const ValueKey('visual-header-moveto-0-footer')));
    await tester.pumpAndSettle();
    expect(await markupOf(tester, 'header'), isNot(contains(lines.first)));
    expect(await markupOf(tester, 'footer'), contains(lines.first));

    // Drag: the header's line 1 lands before its line 0.
    final header = await markupOf(tester, 'header');
    final h = header.split('\n');
    expect(h.length, greaterThan(1));
    final from = find.byKey(const ValueKey('visual-header-line-1'));
    final onto = find.byKey(const ValueKey('visual-header-drop-0'));
    await tester.ensureVisible(from);
    final gesture = await tester.startGesture(tester.getCenter(from));
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(tester.getCenter(onto));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    final after = (await markupOf(tester, 'header')).split('\n');
    expect(after.first, h[1]);
    expect(after[1], h[0]);
  });

  testWidgets('an image gets a size and an alignment on the page, written '
      'as ![name|size|align] and honoured by the preview', (tester) async {
    final money = await seededMoney();
    money.reportImages['logo.png'] = _png;
    await pumpInvoices(tester, money: money);
    await openEditor(tester);
    // the list of fields above the button grows with every field
    await tester.ensureVisible(find.byKey(const ValueKey('invoice-template-image')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('invoice-template-image')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-image-logo.png')));
    await tester.pumpAndSettle();
    // The new image element is selected with its controls.
    expect(_keyPrefix('visual-header-image-size-'), findsOneWidget);
    await tester.ensureVisible(find.text('Large'));
    await tester.pump();
    await tester.tap(find.text('Large'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.format_align_center));
    await tester.pumpAndSettle();
    expect(await markupOf(tester, 'header'), contains('![logo.png|l|center]'));

    // Preview draws it large and centred.
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('report-designer-mode')),
        matching: find.text('Preview')));
    await tester.pumpAndSettle();
    final image = tester.widget<Image>(find.descendant(
        of: find.byKey(const ValueKey('report-designer-preview')),
        matching: find.byType(Image)));
    expect(image.height, ReportImageSize.large.height);
    final align = tester.widget<Align>(find.ancestor(
        of: find.byWidget(image), matching: find.byType(Align)).first);
    expect(align.alignment, Alignment.center);
  });

  testWidgets('a template that does not render says which band and why; '
      'the structural documents have chips', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    for (final doc in ['coa', 'badges', 'space_codes']) {
      expect(find.byKey(ValueKey('invoice-template-doc-$doc')), findsOneWidget,
          reason: doc);
    }
    await tester.tap(find.text('Markup'));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('invoice-template-footer')),
        '{{ number | nosuchfilter }}');
    await tester.tap(find.text('Visual'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(
        of: find.byKey(const ValueKey('report-designer-mode')),
        matching: find.text('Preview')));
    await tester.pumpAndSettle();
    final error = tester.widget<Text>(
        find.byKey(const ValueKey('report-designer-preview-error')));
    expect(error.data, allOf(contains('— Footer: '), contains('{{ number | nosuchfilter }}')));

    // The buttons that print the draft say it in the same words.
    await tester.tap(find.byKey(const ValueKey('invoice-template-quick-preview')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text(error.data!)), findsOneWidget);
  });

  testWidgets('leaving with unsaved work asks; Keep editing stays, Discard '
      'leaves', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    await pickPreset(tester, 'simple');
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-designer-discard')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('report-designer-keep-editing')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-editor-page')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('report-designer-discard')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('report-editor-page')), findsNothing);
  });

  testWidgets('a language with its own bands wears a dot, and the overlay '
      'can be cleared back to the default', (tester) async {
    await pumpInvoices(tester, money: await seededMoney());
    await openEditor(tester);
    expect(find.byKey(const ValueKey('invoice-template-lang-own-fr')),
        findsNothing);
    await tester.tap(find.byKey(const ValueKey('invoice-template-lang-fr')));
    await tester.pumpAndSettle();
    await pickPreset(tester, 'simple');
    expect(find.byKey(const ValueKey('invoice-template-lang-own-fr')),
        findsOneWidget);
    await tester.ensureVisible(
        find.byKey(const ValueKey('invoice-template-clear-overlay')));
    await tester.tap(
        find.byKey(const ValueKey('invoice-template-clear-overlay')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('invoice-template-lang-own-fr')),
        findsNothing);
  });

  testWidgets('with the flag off the editor stays a sheet', (tester) async {
    final money = await seededMoney();
    await pumpInvoices(
      tester,
      money: money,
      workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'reportDesigner': false}),
    );
    await tapInvoicingTool(tester, 'invoice-template-button');
    expect(find.byKey(const ValueKey('report-editor-page')), findsNothing);
    expect(find.byKey(const ValueKey('invoice-template-header')), findsOneWidget);
  });
}
