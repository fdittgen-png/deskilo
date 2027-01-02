// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place of the building on an invoice line: chosen on the line, sent with it, asked for at its field in words, and the
// reason a checked line without VAT gives.
import 'package:deskilo/core/demo/data/money/standalone/demo_standalone_rules.dart' show demoStandaloneLine;
import 'package:deskilo/features/money/domain/invoice_goods.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/domain/standalone_missing.dart' show standaloneLineMissing;
import 'package:deskilo/features/money/presentation/standalone/commercial_document_draft.dart';
import 'package:deskilo/features/money/presentation/standalone/line_asks.dart';
import 'package:deskilo/features/money/presentation/standalone/line_no_vat_reason.dart';
import 'package:deskilo/features/money/presentation/standalone/previewed_document_card.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();
const _country = ValueKey('standalone-line-0-place-country');
const _owes = ValueKey('standalone-line-0-place-owes');

/// A line of a draft as the server answers it, [more] beyond its usual facts.
StandaloneLine _line(Map<String, Object?> more) => StandaloneLine.fromJson(
  JsonReader.of({
    'line_id': 'l-1',
    'description': 'Roof',
    'quantity': '1',
    'unit': {'code': 'hour', 'label': 'h', 'un_ece_code': 'HUR'},
    'unit_price': '100',
    'supply': 'property',
    ...more,
  }, context: 'test'),
);

/// Shows the editor of [form] in a window [width] wide; [invoice] is false on a quote. Answers the line as it would be saved.
Future<StandaloneLine Function()> _pump(WidgetTester tester, StandaloneLineForm form, {double width = 390, bool invoice = true}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  addTearDown(form.dispose);
  late BuildContext page;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [asksGoodsOrServiceProvider.overrideWithValue(false)],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) {
                page = context;
                return StandaloneLineEditor(
                  index: 0,
                  form: form,
                  rates: const [],
                  asksPlace: invoice,
                  onChanged: () => setState(() {}),
                  onRemove: null,
                );
              },
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return () => form.toLine(page);
}

/// A frozen line with [category], for [supply], on a building in [place], as the Demo freezes it.
InvoiceLine _frozen(String category, {String supply = 'general', String place = ''}) => invoiceLineFromSnapshot(
  demoStandaloneLine(1, _line({'supply': supply}), 20, currency: 'EUR', goods: null, vat: (category: category, place: place)).line!,
);

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at ${width.toInt()}, a building abroad is chosen and confirmed on the line', (tester) async {
      final form = StandaloneLineForm(from: _line({}))..more.value = true;
      final saved = await _pump(tester, form, width: width);
      expect(find.byKey(_owes), findsNothing);
      expect(saved().toWire().keys, isNot(contains('place_country')));
      await tester.enterText(find.byKey(_country), 'DE');
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      expect(saved().toWire(), allOf(containsPair('place_country', 'DE'), containsPair('place_vat_reviewed', false)));
      await tester.ensureVisible(find.byKey(_owes));
      await tester.tap(find.byKey(_owes));
      await tester.pumpAndSettle();
      expect(saved().toWire(), containsPair('place_vat_reviewed', true));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (fact, country, owes, words) in [
    (StandaloneLineFact.placeVat, 'DE', false, _en.buildingPlaceAskOwes),
    (StandaloneLineFact.placeVatBuyer, 'DE', true, _en.buildingPlaceAskBuyer),
    (StandaloneLineFact.placeCountry, 'XX', false, _en.buildingPlaceUnknown),
  ]) {
    testWidgets('${fact.wire} opens the line and is said at the field', (tester) async {
      expect(standaloneLineMissing('line_1_${fact.wire}')?.fact, fact);
      final form = StandaloneLineForm(from: _line({'place_country': country, 'place_vat_reviewed': owes}))
        ..asking.parts = {fact};
      await _pump(tester, form);
      expect(find.text(words), findsOneWidget);
      expect(form.firstAsk, fact);
    });
  }

  for (final (name, change) in <(String, void Function(CommercialDocumentDraft, StandaloneLineForm))>[
    ('customer', (doc, _) => doc.customerChosen('somebody else')),
    (
      'kind of service',
      (_, form) => form
        ..sell(const InvoiceGoodsItem(id: 'g-1', name: 'Beam', unit: 'piece'))
        ..sell(null),
    ),
  ]) {
    testWidgets('another $name switches the confirmation off, and the closed line opens to show it', (tester) async {
      final form = StandaloneLineForm(from: _line({'place_country': 'DE', 'place_vat_reviewed': true}));
      final doc = CommercialDocumentDraft()..lines.add(form);
      final saved = await _pump(tester, form);
      form.more.value = false;
      await tester.pumpAndSettle();
      expect(find.byKey(_owes), findsNothing);
      change(doc, form);
      // the page around the line draws again after such a choice
      tester.element(find.byType(StandaloneLineEditor)).markNeedsBuild();
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(find.byKey(_owes)).value, isFalse);
      expect(saved().placeVatReviewed, isFalse);
    });
  }

  testWidgets('another country switches the confirmation off', (tester) async {
    final form = StandaloneLineForm(from: _line({'place_country': 'DE', 'place_vat_reviewed': true}))..more.value = true;
    final saved = await _pump(tester, form);
    await tester.enterText(find.byKey(_country), 'AT');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(find.byKey(_owes)).value, isFalse);
    expect(saved().placeCountry, 'AT');
  });

  testWidgets('a line at home and two abroad each say their own', (tester) async {
    await tester.pumpWidget(
      ProviderScope(overrides: [businessNoVatProvider.overrideWithValue(null)], child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: PreviewedDocumentCard(
            preview: PreviewedDocument(
              missing: const [],
              currency: 'EUR',
              lines: [
                _frozen('', supply: 'property'),
                _frozen('AE', supply: 'property', place: 'DE'),
                _frozen('G', supply: 'property', place: 'CH'),
              ],
            ),
          ),
        ),
      )),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('No VAT'), findsNWidgets(2));
    expect(find.textContaining('stands in Germany'), findsOneWidget);
    expect(find.textContaining('stands in Switzerland'), findsOneWidget);
  });

  testWidgets('a quote, a general service and an article have no place', (tester) async {
    await _pump(tester, StandaloneLineForm(from: _line({}))..more.value = true, invoice: false);
    expect(find.byKey(_country), findsNothing);
    final general = StandaloneLineForm(from: _line({'supply': 'general', 'place_country': 'DE'}))..more.value = true;
    final saved = await _pump(tester, general);
    expect(find.byKey(_country), findsNothing);
    expect(saved().toWire().keys, isNot(contains('place_country')));
  });

  test('a checked line says why it has no VAT, from what was frozen', () {
    String? why(InvoiceLine line) => lineNoVatReason(_en, line);
    expect(why(_frozen('AE', supply: 'property', place: 'DE')), 'No VAT: the building stands in Germany, the VAT is owed there');
    expect(why(_frozen('G', supply: 'property', place: 'CH')), 'No VAT: the building stands in Switzerland, the VAT is owed there');
    expect(why(_frozen('AE')), 'No VAT: the customer owes the VAT');
    expect(why(_frozen('G')), 'No VAT: the customer is outside the EU');
    expect(why(_frozen('AE', supply: 'property')), 'No VAT: set this way for this customer');
    expect(why(_frozen('')), isNull);
  });
}
