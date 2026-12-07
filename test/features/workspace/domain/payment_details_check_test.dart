// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4647 -- the bank details of each Demo country: what is accepted, and what is refused with which problem.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/country/country_catalog.dart';
import 'package:deskilo/features/workspace/domain/payment_details_check.dart';
import 'package:deskilo/features/workspace/domain/payment_instructions.dart';
import 'package:flutter_test/flutter_test.dart';

PaymentDetailProblem? ibanProblem(String raw) => paymentDetailProblems(
  PaymentInstructions(iban: raw),
  BankingScheme.sepa,
)['iban'];
PaymentDetailProblem? qrIbanProblem(String raw) => paymentDetailProblems(
  PaymentInstructions(qrIban: raw),
  BankingScheme.ch,
)['qrIban'];
PaymentDetailProblem? bicProblem(String raw) => paymentDetailProblems(
  PaymentInstructions(bic: raw),
  BankingScheme.sepa,
)['bic'];
PaymentDetailProblem? bankCodeProblem(String raw, BankingScheme scheme) =>
    paymentDetailProblems(
      PaymentInstructions(bankCode: raw),
      scheme,
    )['bankCode'];

void main() {
  group('an IBAN', () {
    const valid = {
      'FR': 'FR14 2004 1010 0505 0001 3M02 606',
      'DE': 'DE89 3704 0044 0532 0130 00',
      'CH': 'CH93 0076 2011 6238 5295 7',
      'GB': 'GB29 NWBK 6016 1331 9268 19',
      'IT': 'IT60 X054 2811 1010 0000 0123 456',
    };
    for (final MapEntry(key: country, value: iban) in valid.entries) {
      test('of $country is accepted, with or without spaces, in any case', () {
        expect(ibanProblem(iban), isNull);
        expect(ibanProblem(iban.replaceAll(' ', '').toLowerCase()), isNull);
      });
    }

    const refused = {
      'FR15 2004 1010 0505 0001 3M02 606':
          PaymentDetailProblem.ibanCheckDigits, // check digits changed
      'DE89 3704 0044 0532 0130 01':
          PaymentDetailProblem.ibanCheckDigits, // last digit mistyped
      // a character short: its check digits no longer match (the country's exact length is the server's, DKP03)
      'CH93 0076 2011 6238 5295': PaymentDetailProblem.ibanCheckDigits,
      'GB29 NWBK 6016 1331 9268 1': PaymentDetailProblem.ibanCheckDigits,
      'IT60 X054 2811 1010 0000 0123 45!':
          PaymentDetailProblem.ibanShape, // not a letter or digit
      '1234 5678': PaymentDetailProblem.ibanShape,
    };
    for (final MapEntry(key: iban, value: problem) in refused.entries) {
      test(
        '"$iban" is refused: ${problem.name}',
        () => expect(ibanProblem(iban), problem),
      );
    }

    test(
      'empty is not a problem: every field is optional',
      () => expect(ibanProblem('  '), isNull),
    );
  });

  group('a QR-IBAN', () {
    test(
      'of Switzerland with a bank number between 30000 and 31999 is accepted',
      () {
        expect(qrIbanProblem('CH44 3199 9123 0008 8901 2'), isNull);
      },
    );
    test('an ordinary Swiss IBAN is refused as no QR-IBAN', () {
      expect(
        qrIbanProblem('CH93 0076 2011 6238 5295 7'),
        PaymentDetailProblem.qrIbanRange,
      );
    });
    test('a mistyped one is refused by its check digits first', () {
      expect(
        qrIbanProblem('CH44 3199 9123 0008 8901 3'),
        PaymentDetailProblem.ibanCheckDigits,
      );
    });
  });

  group('a BIC', () {
    for (final bic in [
      'AGRIFRPP',
      'DEUTDEFF',
      'UBSWCHZH80A',
      'UBSW CH ZH 80A',
      'NWBKGB2L',
      'BCITITMM',
      'CHASUS33',
    ]) {
      test('$bic is accepted', () => expect(bicProblem(bic), isNull));
    }
    for (final bic in ['AGRIFRP', 'DEUTDEFF5', '1234FRPP', 'AGRI-FRPP-XX']) {
      test(
        '"$bic" is refused',
        () => expect(bicProblem(bic), PaymentDetailProblem.bicShape),
      );
    }
  });

  group('a bank code by the scheme', () {
    test('a UK sort code has six digits', () {
      expect(bankCodeProblem('20-00-00', BankingScheme.uk), isNull);
      expect(
        bankCodeProblem('20-00-0', BankingScheme.uk),
        PaymentDetailProblem.bankCodeShape,
      );
    });
    test('a US routing number has nine digits and its check digit', () {
      expect(bankCodeProblem('021000021', BankingScheme.us), isNull);
      expect(
        bankCodeProblem('021000022', BankingScheme.us),
        PaymentDetailProblem.bankCodeShape,
      );
      expect(
        bankCodeProblem('02100002', BankingScheme.us),
        PaymentDetailProblem.bankCodeShape,
      );
    });
    test('a Canadian transit and institution number has eight digits', () {
      expect(bankCodeProblem('12345-003', BankingScheme.ca), isNull);
      expect(
        bankCodeProblem('12345-03', BankingScheme.ca),
        PaymentDetailProblem.bankCodeShape,
      );
    });
    test(
      'an IBAN country\'s bank code is part of its IBAN and not checked alone',
      () {
        expect(bankCodeProblem('30004', BankingScheme.sepa), isNull);
      },
    );
  });

  test('every problem is named by its field, and a right form has none', () {
    const wrong = PaymentInstructions(
      iban: 'DE89 3704 0044 0532 0130 01',
      qrIban: 'CH93 0076 2011 6238 5295 7',
      bic: 'DEUTDEF',
      paypalMe: 'atelier du marche',
    );
    expect(paymentDetailProblems(wrong, BankingScheme.ch), {
      'iban': PaymentDetailProblem.ibanCheckDigits,
      'qrIban': PaymentDetailProblem.qrIbanRange,
      'bic': PaymentDetailProblem.bicShape,
      'paypalMe': PaymentDetailProblem.paypalSpace,
    });
    expect(
      paymentDetailProblems(wrong, BankingScheme.sepa),
      isNot(contains('qrIban')),
      reason: 'only a Swiss space states a QR-IBAN',
    );
    const right = PaymentInstructions(
      iban: 'FR14 2004 1010 0505 0001 3M02 606',
      bic: 'AGRIFRPP',
      paypalMe: 'atelier',
    );
    expect(paymentDetailProblems(right, BankingScheme.sepa), isEmpty);
  });

  group('a refusal of the server', () {
    test('names the field and its problem, so it shows under that field', () {
      expect(paymentDetailRefusal(DkCode.dkp03, 'iban'), (
        field: 'iban',
        problem: PaymentDetailProblem.ibanShape,
      ));
      expect(paymentDetailRefusal(DkCode.dkp04, 'qr_iban'), (
        field: 'qrIban',
        problem: PaymentDetailProblem.ibanCheckDigits,
      ));
      expect(paymentDetailRefusal(DkCode.dkp05, 'bic'), (
        field: 'bic',
        problem: PaymentDetailProblem.bicShape,
      ));
      expect(paymentDetailRefusal(DkCode.dkp06, 'qr_iban'), (
        field: 'qrIban',
        problem: PaymentDetailProblem.qrIbanRange,
      ));
      expect(paymentDetailRefusal(DkCode.dkp07, 'bank_code'), (
        field: 'bankCode',
        problem: PaymentDetailProblem.bankCodeShape,
      ));
      expect(paymentDetailRefusal(DkCode.dkp08, 'paypal_me'), (
        field: 'paypalMe',
        problem: PaymentDetailProblem.paypalSpace,
      ));
    });
    test(
      'any other refusal, or one without its field, is not a payment detail',
      () {
        expect(paymentDetailRefusal(DkCode.dkn01, null), isNull);
        expect(paymentDetailRefusal(DkCode.dkp03, null), isNull);
      },
    );
  });
}
