// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a business that charges no VAT reads about VAT: that it does not apply, and nothing else. No net beside a total, no
// "the sale is exempt", no VAT of 0.00, no switch for a price with VAT. What a document froze for another reason stays.
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/previewed_document.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/quotes/document_vat_lines.dart';
import 'package:deskilo/features/money/presentation/standalone/previewed_document_card.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_editor.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_line_form.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_missing_text.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_missing_sales_tax.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_detail_view.dart';
import 'package:deskilo/features/money/presentation/widgets/vat_rate_editor.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo/l10n/app_localizations_fr.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';
import 'purchase_tax_kit.dart';
import 'supplier_bill_vat_fixture.dart';

final _en = AppLocalizationsEn();

/// The providers of an exempt business whose own sentence about VAT is [wording].
List<Override> _withoutVat([String wording = '']) =>
    replacingOverrides(standardTestOverrides(), [businessNoVatProvider.overrideWithValue((exempt: true, wording: wording))]);

/// The totals of one group in [category] at 0 %, as the server freezes them.
QuoteTotals _untaxed(String category, {String reason = ''}) => QuoteTotals.fromJson(
  JsonReader.of({
    'total_cents': 54000,
    'currency': 'EUR',
    'vat_totals': [
      {'percent': 0, 'category': category, 'net_cents': 54000, 'vat_cents': 0, 'gross_cents': 54000, 'exemption_reason': reason},
    ],
  }, context: 'totals'),
);

/// The texts under [widget] in such a business.
Future<List<String>> _said(WidgetTester tester, Widget widget, List<Override> overrides) async {
  await pumpApp(tester, Scaffold(body: SingleChildScrollView(child: widget)), overrides: overrides);
  await tester.pumpAndSettle();
  return [for (final t in tester.widgetList<Text>(find.descendant(of: find.byWidget(widget), matching: find.byType(Text)))) t.data ?? ''];
}

/// A document of one line without VAT, as the server previews it.
final _preview = PreviewedDocument.fromJson({
  'missing': <String>[],
  'preview': {
    'lines': [
      {
        'kind': 'service', 'label': 'Massage', 'supply': 'general', 'vat_percent': 0, 'vat_category': 'E',
        'commercial': {
          'version': 1, 'line_id': 'a', 'quantity': '1',
          'unit': {'code': 'unit', 'label': 'x', 'un_ece_code': 'C62'},
          'unit_price': {'amount': '60', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
          'supply': 'general', 'tax_facts': <String, Object?>{},
          'amounts': {'currency': 'EUR', 'net_minor': '6000', 'tax_minor': '0', 'gross_minor': '6000'},
        },
      },
    ],
    'total_cents': 6000,
    'currency': 'EUR',
    'vat_totals': [
      {'percent': 0, 'category': 'E', 'gross_cents': 6000, 'net_cents': 6000, 'vat_cents': 0},
    ],
  },
});

void main() {
  group('under the total of a quote or an order', () {
    testWidgets('VAT does not apply, said once and with no net', (tester) async {
      expect(await _said(tester, DocumentVatLines(totals: _untaxed('E')), _withoutVat()), [_en.documentVatNotApplicable]);
    });

    testWidgets('the sentence of the business stands in its place', (tester) async {
      const own = 'TVA non applicable, art. 293 B du CGI';
      expect(await _said(tester, DocumentVatLines(totals: _untaxed('E')), _withoutVat(own)), [own]);
    });

    testWidgets('a document frozen with another reason keeps it', (tester) async {
      final lines = await _said(tester, DocumentVatLines(totals: _untaxed('AE')), _withoutVat());
      expect(lines.last, _en.documentNoVatLine(_en.documentNoVatReverseCharge));
    });
  });

  testWidgets('a previewed document has its total and no line of VAT', (tester) async {
    final said = await _said(tester, PreviewedDocumentCard(preview: _preview), _withoutVat());
    expect(said, contains(_en.standaloneInvoicePreviewTotal));
    expect(said, isNot(contains(_en.standaloneInvoicePreviewNet)));
    expect(said, isNot(contains(_en.standaloneInvoicePreviewTax)));
    expect(said.where((t) => t.contains(_en.documentNoVatExempt)), isEmpty);
  });

  testWidgets('a business that charges VAT still reads the reason and the amounts', (tester) async {
    final said = await _said(tester, PreviewedDocumentCard(preview: _preview),
        replacingOverrides(standardTestOverrides(), [businessNoVatProvider.overrideWithValue(null)]));
    expect(said, containsAll([_en.standaloneInvoicePreviewNet, _en.standaloneInvoicePreviewTax]));
    expect(said, contains(_en.documentNoVatLine(_en.documentNoVatExempt)));
  });

  for (final noVat in ['VAT does not apply', null]) {
    testWidgets('a line ${noVat == null ? 'asks' : 'does not ask'} whether its price includes VAT', (tester) async {
      final form = StandaloneLineForm(from: const StandaloneLine(description: 'Work', quantity: '1', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'H87', unitPrice: '10', grossPrice: true));
      await _said(
        tester,
        StandaloneLineEditor(index: 0, form: form, rates: const [], noVat: noVat, onChanged: () {}, onRemove: null),
        standardTestOverrides(),
      );
      // the question stands in the opened part of a line
      await tester.tap(find.byKey(const ValueKey('standalone-line-0-more')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('standalone-line-0-gross'), skipOffstage: false), noVat == null ? findsOneWidget : findsNothing);
      expect(find.textContaining(_en.standaloneInvoiceLineGross, skipOffstage: false), noVat == null ? findsWidgets : findsNothing);
    });
  }

  for (final charges in [false, true]) {
    testWidgets('the bill of a supplier without VAT says 0.00 only where VAT is charged ($charges)', (tester) async {
      final bill = supplierBill('B', DateTime(2026, 5, 4), [billLine(12000, 0, 0, 0)]);
      final purchases = purchasesWithoutDocument()..held.add(bill);
      await pumpPurchaseTax(
        tester,
        const Scaffold(
          body: PurchaseDetailView(workspaceId: 'ws-1', purchaseId: 'B', canPay: false, canCapture: false, canDecide: false),
        ),
        overrides: replacingOverrides(standardTestOverrides(), purchaseTaxOverrides(purchases, purchases.taxes, chargesVat: charges)),
        page: true,
      );
      expect(find.byKey(const ValueKey('purchase-total')), findsOneWidget);
      expect(find.textContaining(_en.purchasesTaxField), charges ? findsWidgets : findsNothing);
    });
  }

  group('the field of a rate', () {
    test('a stored rate of zero is shown as 0', () {
      final draft = VatRateDraft(const VatRate(id: 'z', label: 'Exports', percent: 0));
      addTearDown(draft.dispose);
      expect(draft.percent.text, '0');
    });
    test('a row just added waits empty for its percent', () {
      final draft = VatRateDraft(const VatRate(label: '', percent: 0));
      addTearDown(draft.dispose);
      expect(draft.percent.text, '');
    });
  });

  group('a charge recorded with VAT', () {
    test('the refusal names the line and its rate, as the reader writes it', () {
      expect(invoiceMissingLabel(_en, 'line_2_vat_charged:5.5'), _en.invoiceMissingLineChargedVat('2', '5.5%'));
      expect(invoiceMissingLabel(AppLocalizationsFr(), 'line_2_vat_charged:5.5'), contains('la ligne 2 a été enregistrée avec 5,5'));
    });
    test('beside the cause, in the sentence of a document', () {
      expect(standaloneMissingList(_en, ['vat_charged_not_registered', 'line_1_vat_charged:20']),
          '${_en.invoiceMissingVatNotRegistered}; ${_en.invoiceMissingLineChargedVat('1', '20%')}');
    });
  });
}
