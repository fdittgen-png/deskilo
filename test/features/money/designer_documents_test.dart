// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The designer shows what will print: its quick preview and its PDF take the
// design the open draft gives the document, a layout as well as bands, with the
// texts, the title, the paper and the marks of the document. Without an invoice
// it prints a sample that says it is one.
import 'dart:async';
import 'dart:typed_data';

import 'package:deskilo/core/l10n/context_l10n.dart' show englishL10n;
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/presentation/report_kind_labels.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_template_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';
import '../../helpers/pdf_text.dart';
import '../../helpers/real_async.dart';

/// A layout that tells which design was used and greets with a text of the business.
const _layout = '<report-layout><body><text>Layout {{ number }}: {{ text.greeting }}</text></body></report-layout>';

/// A layout the engine refuses.
const _broken = '<report-layout><body><no-such-element/></body></report-layout>';

/// The design of [kind] by that layout, with the greeting it says.
InvoicePdfTemplate _designed(String kind, {String layout = _layout}) =>
    InvoicePdfTemplate(layouts: {kind: layout}, texts: const {'greeting': 'Happy spring'});

/// What the designer hands to the person's other apps.
typedef _Shared = List<({List<int> bytes, String name})>;

/// Opens the designer of a business that saved [template] on the document [kind].
Future<_Shared> _open(
  WidgetTester tester,
  String kind,
  InvoicePdfTemplate template, {
  bool invoiced = true,
  bool standard = false,
  bool development = false,
  String? paper,
}) async {
  final (:context, :ref, :shared) = await pumpLetterBusiness(tester,
      template: template, invoiced: invoiced, standard: standard, development: development, paper: paper);
  if (!context.mounted) throw StateError('the page is gone');
  unawaited(showInvoiceTemplateSheet(context, ref));
  await tester.pumpAndSettle();
  await _tap(tester, 'invoice-template-doc-$kind');
  return shared;
}

/// Taps what has the key [key], once it is in view.
Future<void> _tap(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Takes the layout away from the open draft, without saving it.
Future<void> _removeLayout(WidgetTester tester) async {
  await _tap(tester, 'report-layout-remove');
  await _tap(tester, 'report-designer-replace-confirm');
  // the notice about it lies over the buttons below
  await tester.pump(const Duration(seconds: 10));
  await tester.pumpAndSettle();
}

/// Asks the designer for its PDF, which [shared] receives.
Future<({List<String> pages, String name, double width})> _pdf(WidgetTester tester, _Shared shared) async {
  await _tap(tester, 'invoice-template-pdf');
  await tester.tap(find.byKey(const ValueKey('invoice-template-share')));
  await untilRealAndPumped(tester, () => shared.isNotEmpty, what: 'the file of the designer');
  await tester.pumpAndSettle();
  final bytes = Uint8List.fromList(shared.single.bytes);
  return (
    pages: [for (final page in pdfPageTexts(bytes)) page.join(' ')],
    name: shared.single.name,
    width: pdfPageSizes(bytes).first.width,
  );
}

void main() {
  final sample = englishL10n.setupGrowSampleNumber;

  testWidgets('the quick preview of a quote shows its own layout with the texts of the draft', (tester) async {
    await _open(tester, 'quote', _designed('quote'));
    await _tap(tester, 'invoice-template-quick-preview');
    expect(find.textContaining(': Happy spring'), findsOneWidget);
    expect(find.text(englishL10n.reportPreviewSimulated), findsOneWidget);
  });

  testWidgets('the PDF of a quote is printed from its own layout', (tester) async {
    final shared = await _open(tester, 'quote', _designed('quote'));
    expect((await _pdf(tester, shared)).pages.join(), contains(': Happy spring'));
  });

  testWidgets('a quote nobody designed is shown as the standard letter, in the language that is edited',
      (tester) async {
    await _open(tester, 'quote', InvoicePdfTemplate.empty, standard: true);
    await _tap(tester, 'invoice-template-lang-fr');
    await _tap(tester, 'invoice-template-quick-preview');
    expect(find.text('Cordialement'), findsOneWidget);
  });

  testWidgets('the PDF of an invoice is a copy of the newest one, printed from the layout of the draft',
      (tester) async {
    final shared = await _open(tester, 'invoice', _designed('invoice'));
    final text = (await _pdf(tester, shared)).pages.join();
    expect(text, allOf(contains('Layout F-2026-1: Happy spring'), isNot(contains(sample))));
  });

  testWidgets('the draft wins over the saved design: a removed layout does not print', (tester) async {
    final shared = await _open(tester, 'invoice', _designed('invoice'));
    await _removeLayout(tester);
    final text = (await _pdf(tester, shared)).pages.join();
    expect(text, allOf(contains('F-2026-1'), isNot(contains('Happy spring'))));
  });

  testWidgets('the PDF of a reminder is printed from its layout, about the newest invoice', (tester) async {
    final shared = await _open(tester, 'r1', _designed('r1'));
    expect((await _pdf(tester, shared)).pages.join(), contains('Layout F-2026-1: Happy spring'));
  });

  testWidgets('the draft wins over the saved design of a reminder too', (tester) async {
    final shared = await _open(tester, 'r1', _designed('r1'));
    await _removeLayout(tester);
    final text = (await _pdf(tester, shared)).pages.join();
    expect(text, allOf(contains('F-2026-1'), isNot(contains('Happy spring'))));
  });

  for (final kind in ['invoice', 'proforma', 'r1', 'quote']) {
    testWidgets('without an invoice the PDF of $kind is a sample, and each page says so', (tester) async {
      final shared = await _open(tester, kind, InvoicePdfTemplate.empty, invoiced: false);
      final pages = (await _pdf(tester, shared)).pages;
      expect(pages, everyElement(contains(sample)));
    });
  }

  testWidgets('a letter has its own title, and the paper of the business', (tester) async {
    final shared = await _open(tester, 'quote', InvoicePdfTemplate.empty, paper: 'Letter');
    final made = await _pdf(tester, shared);
    expect(made.name.toLowerCase(), '${reportKindLabel(englishL10n, reportKindById('quote')!).toLowerCase()}.pdf');
    expect(made.width, closeTo(612, 1));
  });

  testWidgets('the sample of a reminder is on the paper of the business', (tester) async {
    final shared = await _open(tester, 'r1', InvoicePdfTemplate.empty, invoiced: false, paper: 'Letter');
    expect((await _pdf(tester, shared)).width, closeTo(612, 1));
  });

  testWidgets('a development business says so on the PDF of a letter', (tester) async {
    final shared = await _open(tester, 'quote', InvoicePdfTemplate.empty, development: true);
    expect((await _pdf(tester, shared)).pages, everyElement(contains(englishL10n.developmentWatermark)));
  });

  for (final kind in ['quote', 'invoice', 'r1']) {
    testWidgets('a layout of $kind that cannot be filled says why, and nothing is handed out', (tester) async {
      final shared = await _open(tester, kind, _designed(kind, layout: _broken));
      await _tap(tester, 'invoice-template-quick-preview');
      expect(find.textContaining('no-such-element'), findsOneWidget);
      expect(find.byKey(const ValueKey('report-quick-preview')), findsNothing);
      await tester.pump(const Duration(seconds: 10));
      await tester.pumpAndSettle();
      await _tap(tester, 'invoice-template-pdf');
      await tester.tap(find.byKey(const ValueKey('invoice-template-share')));
      await untilRealAndPumped(tester, () => shared.isNotEmpty || find.textContaining('no-such-element').evaluate().isNotEmpty,
          what: 'the reason or a file');
      expect(shared, isEmpty);
      expect(find.textContaining('no-such-element'), findsOneWidget);
    });
  }
}
