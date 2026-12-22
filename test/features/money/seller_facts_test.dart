// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sheet "What your invoices must state" asks, and what stops its save: the rules alone, without a widget.
import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/seller_facts.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// A business as stored; new and French-like unless a test says otherwise.
SellerFactsHeld _held({
  VatRegime regime = VatRegime.notSubject,
  bool answered = false,
  String vatId = '',
  String legalId = '',
  bool numberWithoutVat = true,
}) => (regime: regime, answered: answered, vatId: vatId, legalId: legalId, numberWithoutVat: numberWithoutVat);

SellerFactsDraft _draft({
  String street = '',
  String postalCode = '',
  String city = '',
  VatRegime? regime,
  String legalId = '',
  String vatId = '',
}) => (street: street, postalCode: postalCode, city: city, regime: regime, legalId: legalId, vatId: vatId);

void main() {
  test('the sheet answers an address, the answer about VAT and the numbers; nothing else', () {
    for (final key in const [
      'seller_address',
      'seller_regime_unconfirmed',
      'seller_tax_number',
      'seller_vat_id',
      'seller_vat_id_format',
      'seller_uid_format',
      'seller_bn_format',
    ]) {
      expect(sellerFactsCanAnswer([key]), isTrue, reason: key);
    }
    expect(
      sellerFactsCanAnswer(const [
        'seller_region',
        'seller_country_unsupported',
        'seller_site_needs_house',
        'vat_national_currency',
        'buyer_name',
      ]),
      isFalse,
    );
  });

  test('an answer nobody gave is not preselected; a given or a deliberate one is', () {
    expect(sellerAnswerToStartWith(_held()), isNull);
    expect(sellerAnswerToStartWith(_held(answered: true)), VatRegime.notSubject);
    expect(sellerAnswerToStartWith(_held(regime: VatRegime.exempt)), VatRegime.exempt);
  });

  group('what is asked', () {
    test('only the address where the question about VAT is answered', () {
      final asked = sellerFactsAsked(
        const ['seller_address', 'buyer_name'],
        held: _held(answered: true),
        answer: VatRegime.notSubject,
      );
      expect(asked.shown, {SellerFact.address});
      expect(asked.required, {SellerFact.address});
    });

    test('the answer too while nobody gave one: the save would record it', () {
      final asked = sellerFactsAsked(const ['seller_address'], held: _held(), answer: null);
      expect(asked.shown, {SellerFact.address, SellerFact.vatAnswer});
    });

    test('"We charge VAT" asks the VAT number, unless it is stored', () {
      const missing = ['seller_regime_unconfirmed'];
      expect(sellerFactsAsked(missing, held: _held(), answer: VatRegime.vatRegistered).required, {
        SellerFact.vatAnswer,
        SellerFact.vatNumber,
      });
      expect(
        sellerFactsAsked(missing, held: _held(vatId: 'FR12812345678'), answer: VatRegime.vatRegistered).shown,
        {SellerFact.vatAnswer},
      );
    });

    test('a small business without a number is asked its registration number where the country wants one', () {
      const missing = ['seller_regime_unconfirmed'];
      final asked = sellerFactsAsked(missing, held: _held(), answer: VatRegime.exempt);
      expect(asked.required, {SellerFact.vatAnswer, SellerFact.registration});
      for (final held in [
        _held(vatId: 'FR12812345678'),
        _held(legalId: '812345678'),
        _held(numberWithoutVat: false),
      ]) {
        expect(sellerFactsAsked(missing, held: held, answer: VatRegime.exempt).shown, {SellerFact.vatAnswer});
      }
    });

    test('an association may leave its registration number empty', () {
      final asked = sellerFactsAsked(
        const ['seller_regime_unconfirmed'],
        held: _held(),
        answer: VatRegime.notSubject,
      );
      expect(asked.shown, contains(SellerFact.registration));
      expect(asked.required, isNot(contains(SellerFact.registration)));
    });

    test('the numbers the document named, under the answer it was judged with', () {
      final registered = _held(regime: VatRegime.vatRegistered, answered: true, vatId: 'GB1');
      expect(
        sellerFactsAsked(const ['seller_vat_id_format'], held: registered, answer: VatRegime.vatRegistered).shown,
        {SellerFact.vatNumber},
      );
      final small = _held(regime: VatRegime.exempt, answered: true);
      expect(sellerFactsAsked(const ['seller_tax_number'], held: small, answer: VatRegime.exempt).required, {
        SellerFact.registration,
      });
      // Italy: a small business is named by its VAT number
      expect(sellerFactsAsked(const ['seller_vat_id'], held: small, answer: VatRegime.exempt).required, {
        SellerFact.vatNumber,
      });
    });
  });

  group('what stops the save', () {
    final all = (shown: SellerFact.values.toSet(), required: SellerFact.values.toSet());

    test('every empty field that is required, in the order of the sheet', () {
      final problems = sellerFactsProblems(_draft(), asked: all, reference: ActiveTaxReference.current);
      expect(problems.keys, SellerFactField.values);
      expect(problems[SellerFactField.vatRegime], SellerFactProblem.unanswered);
      expect(problems[SellerFactField.city], SellerFactProblem.empty);
    });

    test('nothing that was not asked', () {
      const none = (shown: <SellerFact>{}, required: <SellerFact>{});
      expect(sellerFactsProblems(_draft(), asked: none, reference: ActiveTaxReference.current), isEmpty);
    });

    test('a VAT number without the form of its country', () {
      const number = (shown: {SellerFact.vatNumber}, required: {SellerFact.vatNumber});
      expect(sellerFactsProblems(_draft(vatId: 'FR12'), asked: number, reference: ActiveTaxReference.current), {
        SellerFactField.vatId: SellerFactProblem.vatIdFormat,
      });
      expect(
        sellerFactsProblems(_draft(vatId: 'FR 12 812345678'), asked: number, reference: ActiveTaxReference.current),
        isEmpty,
      );
    });
  });
}
