// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A document looks on screen as it prints: where a layout prints it, the quick
// view shows the layout, with the business's own logo and what the document
// says beside its design. Bands are shown only where bands print.
import 'dart:async';
import 'dart:convert' show base64Decode;
import 'dart:typed_data';

import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/presentation/invoice_pdf_actions.dart';
import 'package:deskilo/features/money/presentation/invoice_proforma.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/business_letters.dart';

/// A design of the business that names its logo by the role, not by its file.
const _layout = '<report-layout><header height="60pt"><image name="logo" w="40pt" h="40pt"/></header>'
    '<body><text>Mise en page {{ number }}</text></body></report-layout>';

/// A design the engine refuses.
const _broken = '<report-layout><body><no-such-element/></body></report-layout>';

/// The only picture the business uploaded, under the name its phone gave it.
final _logo = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

/// The library of a business that uploaded its logo.
final _library = {'atelier-logo-1-png': _logo};

/// The pictures on screen, by what they hold.
Iterable<Uint8List> _pictures(WidgetTester tester) => tester
    .widgetList<Image>(find.byType(Image))
    .map((image) => image.image)
    .whereType<MemoryImage>()
    .map((image) => image.bytes);

/// Opens the quick view from the open sheet whose keys begin with [prefix].
Future<void> _look(WidgetTester tester, String prefix) async {
  await tester.tap(find.byKey(ValueKey('$prefix-quick')));
  await _turns(tester);
}

/// Lets what a view reads come in; nothing of it asks for a frame.
Future<void> _turns(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Shows an invoice, or its proforma, the way the invoice page does.
Future<void> _openInvoice(
  WidgetTester tester,
  Future<void> Function(BuildContext context, WidgetRef ref, Invoice invoice) open, {
  required InvoicePdfTemplate template,
}) async {
  final (:context, :ref, shared: _) = await pumpLetterBusiness(tester, template: template, pictures: _library);
  final invoice = (await ref.read(invoicesProvider.future)).single;
  if (!context.mounted) return;
  unawaited(open(context, ref, invoice));
  await _turns(tester);
}

void main() {
  final en = AppLocalizationsEn();

  for (final MapEntry(key: kind, value: letter) in businessLetters.entries) {
    testWidgets('the quick view of a $kind shows the layout that prints it, with the logo', (tester) async {
      await openBusinessLetter(tester, kind,
          template: InvoicePdfTemplate(layouts: {kind: _layout}), pictures: _library);
      await _look(tester, letter.prefix);
      expect(find.textContaining('Mise en page'), findsOneWidget);
      expect(_pictures(tester), contains(_logo));
      expect(find.text(en.reportQuickView), findsOneWidget);
    });
  }

  testWidgets('the file of a letter is printed from the same layout', (tester) async {
    final shared = await openBusinessLetter(tester, 'quote', template: const InvoicePdfTemplate(layouts: {'quote': _layout}));
    expect(await shareBusinessLetter(tester, 'quote', shared), contains('Mise en page'));
    expect(shared.single.name, 'quote-QUO-0001.pdf');
  });

  testWidgets('the standard letter is shown in the words it prints', (tester) async {
    await openBusinessLetter(tester, 'quote', standard: true);
    await _look(tester, 'quote-print');
    expect(find.text('Cordialement'), findsOneWidget);
  });

  testWidgets('a layout that cannot be filled shows the bands that print instead, and says so', (tester) async {
    await openBusinessLetter(tester, 'quote', template: const InvoicePdfTemplate(
        layouts: {'quote': _broken}, extraDocs: {'quote': ReportBands(body: 'Bandes du devis')}));
    designFallbacks.take();
    await _look(tester, 'quote-print');
    expect(find.text('Bandes du devis'), findsOneWidget);
    expect(designFallbacks.take(), isTrue);
  });

  testWidgets('while recording, no layout with true people opens', (tester) async {
    await openBusinessLetter(tester, 'quote',
        template: const InvoicePdfTemplate(layouts: {'quote': _layout}),
        overrides: [recordingPrivacyProvider.overrideWithValue(true)]);
    await _look(tester, 'quote-print');
    expect(find.textContaining('Mise en page'), findsNothing);
  });

  testWidgets('the quick view of an invoice shows the layout, under the name of the invoice', (tester) async {
    await _openInvoice(tester, quickViewInvoice, template: const InvoicePdfTemplate(layouts: {'invoice': _layout}));
    expect(find.text('Mise en page F-2026-1'), findsOneWidget);
    expect(find.textContaining('F-2026-1'), findsNWidgets(2), reason: 'the sheet and its name');
    expect(_pictures(tester), contains(_logo));
  });

  testWidgets('an invoice on bands of its own is shown on them', (tester) async {
    await _openInvoice(tester, quickViewInvoice, template: const InvoicePdfTemplate(body: 'Bandes {{ number }}'));
    expect(find.text('Bandes F-2026-1'), findsOneWidget);
  });

  testWidgets('a proforma without a design shows the layout of the invoice', (tester) async {
    await _openInvoice(tester, shareProforma, template: const InvoicePdfTemplate(layouts: {'invoice': _layout}));
    await _look(tester, 'proforma');
    expect(find.textContaining('Mise en page'), findsOneWidget);
  });

  testWidgets('letters the font lacks are named above a layout too', (tester) async {
    await tester.runAsync(() async {
      await openBusinessLetter(tester, 'quote', template: const InvoicePdfTemplate(
          layouts: {'quote': '<report-layout><body><text>שלום</text></body></report-layout>'}));
      await tester.tap(find.byKey(const ValueKey('quote-print-quick')));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 50));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    expect(find.textContaining('U+05E9'), findsOneWidget);
  });
}
