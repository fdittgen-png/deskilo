// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The facts of the business's cancel sheet: the offer read from the server, the compensation's ceiling, and the
// deposit's name on its document following the country (Arrhes in France, each language's ordinary word elsewhere).
import 'package:deskilo/core/documents/deposit_wording.dart';
import 'package:deskilo/features/sessions/domain/business_cancel.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('the offer', () {
    test('paid arrhes seen by whoever issues invoices offer a compensation equal to them', () {
      final offer = BusinessCancelOffer.fromJson(const {
        'booking_id': 'b1',
        'arrhes': true,
        'deposit_state': 'paid',
        'deposit_minor': 1500,
        'currency': 'EUR',
        'compensation_minor': 1500,
      });
      expect(offer.offersCompensation, isTrue);
      expect(offer.returnsPaidDeposit, isTrue);
      expect(offer.compensationMinor, 1500);
    });

    test('an ordinary deposit, or amounts the caller may not see, offer no compensation', () {
      final ordinary = BusinessCancelOffer.fromJson(const {
        'booking_id': 'b1',
        'arrhes': false,
        'deposit_state': 'paid',
        'deposit_minor': 1500,
        'currency': 'EUR',
        'compensation_minor': 0,
      });
      expect(ordinary.offersCompensation, isFalse);
      expect(ordinary.returnsPaidDeposit, isTrue, reason: 'the deposit is still returned in full');
      final hidden = BusinessCancelOffer.fromJson(const {'booking_id': 'b2', 'arrhes': true, 'deposit_state': 'paid'});
      expect(hidden.offersCompensation, isFalse, reason: 'no amount without the right to issue invoices');
      final none = BusinessCancelOffer.fromJson(const {'booking_id': 'b3'});
      expect(none.returnsPaidDeposit, isFalse, reason: 'a booking without a deposit returns nothing');
    });

    test('the answer names the side the server decided and the compensation issued', () {
      final answer = BusinessCancelAnswer.fromJson(
        const {'booking_id': 'b1', 'late': false, 'side': 'business', 'compensation_invoice_id': 'inv-1'},
      );
      expect((answer.late, answer.side, answer.compensationInvoiceId), (false, 'business', 'inv-1'));
    });
  });

  test('a compensation is at most the arrhes, and may be lowered to nothing', () {
    expect(compensationProblem(1500, 1500), isNull);
    expect(compensationProblem(1200, 1500), isNull);
    expect(compensationProblem(0, 1500), isNull);
    expect(compensationProblem(1501, 1500), CompensationProblem.overDeposit);
    expect(compensationProblem(-1, 1500), CompensationProblem.invalid);
    expect(compensationProblem(null, 1500), CompensationProblem.invalid);
  });

  test('the deposit line follows the country: Arrhes in France, the ordinary word elsewhere', () {
    expect(depositLineLabel('Massage', language: 'fr', arrhes: true), 'Arrhes : Massage');
    expect(depositLineLabel('Massage', language: 'fr_FR', arrhes: false), 'Acompte : Massage');
    expect(depositLineLabel(' Massage ', language: 'de', arrhes: false), 'Anzahlung: Massage');
    expect(depositLineLabel('Massage', language: '', arrhes: false), 'Deposit: Massage');
    expect(depositLineLabel('Massage', language: 'en', arrhes: true), 'Deposit (arrhes): Massage');
  });

  test('the remainder line names the deposit invoice in the business\'s language, as the server writes it', () {
    expect(remainderLineLabel('Massage', 'F-0042', language: 'fr_FR'), 'Solde : Massage (acompte facturé n° F-0042)');
    expect(remainderLineLabel(' Massage ', 'R-7', language: 'de'), 'Restbetrag: Massage (Anzahlungsrechnung Nr. R-7)');
    expect(remainderLineLabel('Massage', 'F-1', language: 'es'), 'Saldo: Massage (factura de anticipo n.º F-1)');
    expect(remainderLineLabel('Massage', 'F-1', language: 'it'), 'Saldo: Massage (fattura di acconto n. F-1)');
    expect(remainderLineLabel('Massage', 'F-1', language: ''), 'Balance: Massage (deposit invoice no. F-1)');
  });

  test('the cancellation indemnity is worded and exempted in the business\'s language, as the server writes it', () {
    expect(indemnityLineLabel('Massage', language: 'fr_FR'), "Indemnité d'annulation : Massage");
    expect(indemnityLineLabel(' Massage ', language: 'de'), 'Stornoentschädigung: Massage');
    expect(indemnityLineLabel('Massage', language: ''), 'Cancellation indemnity: Massage');
    expect(indemnityVatReason(language: 'fr'), "Hors champ d'application de la TVA");
    expect(indemnityVatReason(language: 'it'), 'Fuori campo IVA');
    expect(indemnityVatReason(language: 'xx'), 'Outside the scope of VAT');
  });
}
