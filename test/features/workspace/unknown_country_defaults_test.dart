// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5115 -- a business whose stored country the app does not list (a legacy
// row, or an older app reading newer reference data) is never given another
// country's banking fields, wallets, currency or paper. Its stored values stay
// as they are, the settings that need the country say how to recover, and the
// rest of the form keeps working.
import 'package:deskilo/core/country/country_catalog.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/workspace/domain/payment_details_check.dart';
import 'package:deskilo/features/workspace/domain/payment_instructions.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/presentation/screens/workspace_settings_form.dart';
import 'package:deskilo/features/workspace/presentation/widgets/payment_instructions_fields.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_paper_field.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_document_model/paper.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();

bool _has(String key) => find.byKey(Key(key)).evaluate().isNotEmpty;

Set<String> _shown() => {
      for (final k in const ['Iban', 'Bic', 'AccountNumber', 'BankCode', 'QrIban', 'Wero', 'Lydia', 'PaypalMe', 'Wise',
          'BankName', 'CountryRecovery'])
        if (_has('workspaceSettings$k')) k,
    };

Future<PaymentInstructionsDraft> _payment(WidgetTester tester, String country,
    {PaymentInstructions stored = const PaymentInstructions()}) async {
  final draft = PaymentInstructionsDraft(stored);
  addTearDown(draft.dispose);
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: PaymentInstructionsFields(draft: draft, countryCode: country, enabled: true),
      ),
    ),
  );
  return draft;
}

Workspace _workspace(String country, {String? paper}) => Workspace(
      id: 'ws-1',
      name: 'Space',
      countryCode: country,
      currencyCode: 'CHF',
      timezone: 'Europe/Zurich',
      inviteCode: 'X',
      paper: paper,
    );

void main() {
  tearDown(CountryCatalog.reset);

  group('the payment instructions', () {
    testWidgets('an unknown country offers no French field and says how to recover', (tester) async {
      await _payment(tester, 'ZZ');
      expect(_shown(), {'BankName', 'PaypalMe', 'Wise', 'CountryRecovery'});
      expect(find.text(_l10n.countryUnknownRecovery('ZZ')), findsOneWidget);
    });

    testWidgets('a stored value of an unknown country stays shown, as it was stored', (tester) async {
      await _payment(tester, 'zz', stored: const PaymentInstructions(iban: 'FR76 3000 6000 0112 3456 7890 189', lydia: '0612'));
      expect(_shown(), containsAll(['Iban', 'Bic', 'Lydia', 'CountryRecovery']));
      expect(_has('workspaceSettingsWero'), isFalse);
      expect(find.text(_l10n.countryUnknownRecovery('zz')), findsOneWidget, reason: 'the raw value, not a guess');
    });

    testWidgets('a store country of a scheme the app cannot bank in asks for an update', (tester) async {
      CountryCatalog.install(CountryCatalog.countries, unsupported: {'AU'});
      await _payment(tester, 'AU');
      expect(find.text(_l10n.countryUnsupportedRecovery('AU')), findsOneWidget);
      expect(_has('workspaceSettingsIban'), isFalse);
    });

    testWidgets('a listed country shows no recovery', (tester) async {
      await _payment(tester, 'FR');
      expect(_has('workspaceSettingsCountryRecovery'), isFalse);
      expect(_has('workspaceSettingsIban'), isTrue);
    });

    test('without a scheme only what holds everywhere is checked, and saving stays possible', () {
      const typed = PaymentInstructions(bankCode: '12', bankName: 'Bank');
      expect(paymentDetailProblems(typed, null), isEmpty);
      expect(paymentDetailProblems(typed, BankingScheme.us), contains('bankCode'));
      expect(paymentDetailProblems(const PaymentInstructions(iban: 'FR00'), null), contains('iban'));
    });

    test('the bank code of an unknown country or a missing business wears the plain name', () {
      String label(BankingScheme? s) => bankCodeLabelFor(s,
          sortCode: 'sort', routingNumber: 'routing', transitNumber: 'transit', bankCode: 'bank');
      expect(label(null), 'bank');
      expect(label(CountryCatalog.lookup(null)?.scheme), 'bank');
      expect(label(BankingScheme.uk), 'sort');
    });
  });

  group('the paper', () {
    Future<void> pump(WidgetTester tester, String country, Paper? stored) => pumpApp(
          tester,
          Scaffold(body: WorkspacePaperField(countryCode: country, paper: ValueNotifier(stored), enabled: true)),
        );

    testWidgets('an unknown country follows no country: each design keeps its paper, the choice is closed',
        (tester) async {
      await pump(tester, 'ZZ', null);
      expect(find.text(_l10n.workspacePaperByDesign), findsOneWidget);
      expect(find.text(_l10n.countryUnknownRecovery('ZZ')), findsOneWidget);
      expect(find.textContaining('usual in'), findsNothing);
      final field = tester.widget<AppDropdownField<Paper?>>(find.byKey(const Key('workspaceSettingsPaper')));
      expect(field.onChanged, isNull);
    });

    testWidgets('a stored paper of an unknown country stays chosen', (tester) async {
      await pump(tester, 'ZZ', Paper.letter);
      expect(find.text('US Letter'), findsOneWidget);
    });

    test('a business with no known paper prints each document on its design\'s own', () {
      final invoice = reportKindById('invoice')!;
      expect(invoice.printedOn(null), isNull);
      expect(CountryCatalog.lookup('ZZ')?.paper, isNull);
    });
  });

  group('the settings form', () {
    test('an unknown country picked keeps the currency, the zone and the paper as they are', () {
      final form = WorkspaceSettingsForm()..seedOnce(_workspace('CH', paper: 'A4'));
      addTearDown(form.dispose);
      form.pickCountry('ZZ');
      expect(form.countryCode, 'ZZ');
      expect((form.currency.text, form.timezone.text, form.paper.value), ('CHF', 'Europe/Zurich', Paper.a4));
    });
  });
}
