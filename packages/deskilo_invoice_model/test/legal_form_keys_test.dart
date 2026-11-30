// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4535 -- a legal form picked from the country's list is stored with its code and capital beside the composed
// mention; a business that never picked one serialises exactly as before, so no printed mention or frozen copy moves.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:test/test.dart';

void main() {
  test('a free text mention serialises as it always did: no new key', () {
    const legal = InvoiceLegal(legalForm: 'SARL au capital de 7 500 €', registration: 'RCS Saint-Brieuc 680 357 910');
    expect(legal.toJson().keys, isNot(contains('legal_form_code')));
    expect(legal.toJson().keys, isNot(contains('share_capital_cents')));
    expect(InvoiceLegal.fromJson(legal.toJson()), legal);
  });

  test('a picked form keeps its code and capital through the stored json', () {
    const legal = InvoiceLegal(
      legalForm: 'SARL au capital de 7 500 €',
      legalFormCode: 'sarl',
      shareCapitalCents: 750000,
      shareCapitalCurrency: 'EUR',
    );
    final json = legal.toJson();
    expect(json['legal_form'], 'SARL au capital de 7 500 €');
    expect(json['legal_form_code'], 'sarl');
    expect(json['share_capital_cents'], 750000);
    expect(json['share_capital_currency'], 'EUR');
    expect(InvoiceLegal.fromJson(json), legal);
    expect(legal.withEInvoiceAddress(endpointId: 'x', endpointScheme: 'y', subdivision: '', contactEmail: '', contactPhone: '').legalFormCode, 'sarl',
        reason: 'the other editors of the identity do not reset the picked form');
  });

  test('a form without a capital stores the code alone', () {
    final json = const InvoiceLegal(legalForm: 'EI', legalFormCode: 'ei').toJson();
    expect(json['legal_form_code'], 'ei');
    expect(json.keys, isNot(contains('share_capital_cents')));
    expect(json.keys, isNot(contains('share_capital_currency')));
  });

  test('the seller lines replace the three keys as a group and keep every other key', () {
    final stored = <String, Object?>{
      'legal_form': 'old',
      'legal_form_code': 'sas',
      'share_capital_cents': 100,
      'share_capital_currency': 'EUR',
      'payment_terms': '30 days',
      'unknown_future_key': 1,
    };
    final picked = withSellerLines(stored, legalForm: 'GmbH, Stammkapital 25.000 €', registration: 'HRB 1',
        legalFormCode: 'gmbh', shareCapitalCents: 2500000, shareCapitalCurrency: 'EUR');
    expect(picked['legal_form_code'], 'gmbh');
    expect(picked['share_capital_cents'], 2500000);
    expect(picked['payment_terms'], '30 days');
    expect(picked['unknown_future_key'], 1);
    final back = withSellerLines(picked, legalForm: 'My own text', registration: 'HRB 1');
    expect(back.keys, isNot(contains('legal_form_code')), reason: 'going back to free text drops the picked form');
    expect(back.keys, isNot(contains('share_capital_cents')));
    expect(back['legal_form'], 'My own text');
    expect(back['payment_terms'], '30 days');
  });
}
