// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4648 -- the payment instructions show the fields of the business's country: an IBAN and its BIC where accounts are
// named by IBAN (and in the United Kingdom), the account number and the local bank code where banks route by a code,
// a Swiss space's QR-IBAN, and the phone wallets the country row names (Lydia and Wero in France, Wero in Germany,
// neither in the United Kingdom or Canada). A value stored in a field the country does not use is still shown.
import 'package:deskilo/features/workspace/domain/payment_instructions.dart';
import 'package:deskilo/features/workspace/presentation/widgets/payment_instructions_fields.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester,
  String country, {
  PaymentInstructions stored = const PaymentInstructions(),
}) async {
  final draft = PaymentInstructionsDraft(stored);
  addTearDown(draft.dispose);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PaymentInstructionsFields(
            draft: draft,
            countryCode: country,
            enabled: true,
          ),
        ),
      ),
    ),
  );
}

bool _has(String key) => find.byKey(Key(key)).evaluate().isNotEmpty;

Set<String> _shown() => {
  for (final k in const [
    'Iban',
    'Bic',
    'AccountNumber',
    'BankCode',
    'QrIban',
    'Wero',
    'Lydia',
    'PaypalMe',
    'Wise',
    'BankName',
  ])
    if (_has('workspaceSettings$k')) k,
};

void main() {
  const always = {'BankName', 'PaypalMe', 'Wise'};
  final expected = <String, Set<String>>{
    'FR': {...always, 'Iban', 'Bic', 'Wero', 'Lydia'},
    'DE': {...always, 'Iban', 'Bic', 'Wero'},
    'CH': {...always, 'Iban', 'Bic', 'QrIban'},
    'GB': {...always, 'Iban', 'Bic', 'AccountNumber', 'BankCode'},
    'CA': {...always, 'AccountNumber', 'BankCode'},
  };
  for (final MapEntry(key: country, value: fields) in expected.entries) {
    testWidgets('a business in $country sees the fields of its country', (
      tester,
    ) async {
      await _pump(tester, country);
      expect(_shown(), fields);
    });
  }

  testWidgets(
    'a value stored in a field the country does not use is still shown',
    (tester) async {
      await _pump(
        tester,
        'CA',
        stored: const PaymentInstructions(
          iban: 'DE89 3704 0044 0532 0130 00',
          lydia: '0612345678',
        ),
      );
      expect(_shown(), containsAll(['Iban', 'Bic', 'Lydia']));
      expect(_has('workspaceSettingsWero'), isFalse);
    },
  );

  testWidgets(
    'an IBAN is typed in capitals and a Wero number on the phone keypad, each with its helper',
    (tester) async {
      await _pump(tester, 'FR');
      TextField field(String key) => tester.widget<TextField>(
        find.descendant(
          of: find.byKey(Key(key)),
          matching: find.byType(TextField),
        ),
      );
      expect(
        field('workspaceSettingsIban').textCapitalization,
        TextCapitalization.characters,
      );
      expect(field('workspaceSettingsWero').keyboardType, TextInputType.phone);
      expect(field('workspaceSettingsIban').decoration?.helperText, isNotEmpty);
    },
  );
}
