// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The billing customers while the app is being filmed: the list, the record and the form show the invented person the
// documents show, the search works on what is shown, and the form has no way to save it.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_contact.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/recorded_billing_customers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// A company with a contact person, and everything it can be found by.
const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 2,
  capacity: 'business',
  draft: BillingPartyDraft(
    firstName: 'Colette',
    lastName: 'Marchand',
    company: 'Atelier Lumi',
    street: '1 rue du Port',
    postalCode: '34120',
    city: 'Pezenas',
    countryCode: 'FR',
    vatId: 'FR40303265045',
    legalId: '303265045',
    email: 'colette@lumi.example',
    phone: '+33612345678',
  ),
);

/// A private person.
const _hugo = BillingParty(
  subjectId: 'c-2',
  revision: 1,
  draft: BillingPartyDraft(firstName: 'Hugo', lastName: 'Perrault', city: 'Sete', countryCode: 'FR'),
);

const _real = [
  'Colette', 'Marchand', 'Atelier Lumi', 'rue du Port', '34120', 'Pezenas', '303265045', 'colette@', '612345678', 'Hugo',
  'Perrault', 'Sete', //
];

/// The widget keyed [key].
Finder _keyed(String key) => find.byKey(ValueKey(key));

/// Fails for each real detail that is written on the screen or held by one of its fields.
void _expectNothingReal(WidgetTester tester, String where) {
  final texts = [
    for (final w in tester.allWidgets)
      if (w is RichText) w.text.toPlainText() else if (w is EditableText) w.controller.text else if (w is Tooltip) w.message ?? '',
  ];
  for (final word in _real) {
    expect(texts.where((t) => t.contains(word)), isEmpty, reason: '$where shows "$word"');
  }
}

void main() {
  /// The page with both customers, filmed or not.
  Future<FakeBillingCustomerRepository> open(WidgetTester tester, {required bool recording}) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    final repo = FakeBillingCustomerRepository();
    for (final p in [_lumi, _hugo]) {
      repo.seed(workspace.workspaces.first.id, p);
    }
    await pumpApp(
      tester,
      const BillingCustomersScreen(),
      size: const Size(1400, 2600),
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        recordingPrivacyProvider.overrideWithValue(recording),
        billingCustomerRepositoryProvider.overrideWithValue(repo),
      ],
    );
    await tester.pumpAndSettle();
    return repo;
  }

  /// Taps what [target] finds and waits until the screen rests.
  Future<void> tap(WidgetTester tester, Finder target) async {
    await tester.ensureVisible(target.first);
    await tester.tap(target.first);
    await tester.pumpAndSettle();
  }

  final company = recordingName('c-1', 'Atelier Lumi');
  final person = recordingName('c-2', 'Hugo Perrault');

  testWidgets('recording: the list and its search know the names of the documents only', (tester) async {
    await open(tester, recording: true);
    expect(find.text(company), findsWidgets);
    expect(find.text(person), findsWidgets);
    expect(find.text(recordingTown('c-1', 'Pezenas')), findsWidgets);
    _expectNothingReal(tester, 'the list');

    await tester.enterText(_keyed('billing-customers-search'), person);
    await tester.pumpAndSettle();
    expect(find.text(company), findsNothing);
    await tester.enterText(_keyed('billing-customers-search'), 'Lumi');
    await tester.pumpAndSettle();
    expect(find.text(company), findsNothing, reason: 'a real name finds nothing');
  });

  testWidgets('recording: the record and the form show the same person, and nothing can be saved', (tester) async {
    final repo = await open(tester, recording: true);
    await tap(tester, find.text(company));
    expect(find.text(company), findsWidgets);
    _expectNothingReal(tester, 'the record');

    final before = [...repo.calls];
    await tap(tester, _keyed('billing-customer-edit'));
    expect(_keyed('billing-customer-read-only'), findsOneWidget);
    expect(find.text(_en.recordingPrivacyWriteRefused), findsOneWidget);
    _expectNothingReal(tester, 'the form');
    expect(_keyed('billing-customer-save'), findsNothing);
    final fields = tester.widgetList<TextField>(find.byType(TextField));
    expect(fields.where((f) => f.controller?.text == company), isNotEmpty, reason: 'the form holds the invented company');
    expect(fields.where((f) => f.controller?.text == company && (f.enabled ?? true)), isEmpty);

    await tap(tester, _keyed('billing-customer-read'));
    expect(_keyed('billing-customer-read-only'), findsNothing, reason: 'the button closes the form');
    expect(repo.calls.where((c) => !before.contains(c) && !c.startsWith('fetch')), isEmpty);
    final kept = repo.of(FakeWorkspaceRepository.withWorkspace().workspaces.first.id);
    expect(kept.firstWhere((p) => p.subjectId == 'c-1').draft.company, 'Atelier Lumi');
  });

  test('an address, a contact and an account of a customer are invented as well; an empty detail stays empty', () {
    final address = recordingCustomerAddress(
      const CustomerAddress(
        id: 'a-1',
        subjectId: 'c-1',
        draft: CustomerAddressDraft(
          label: 'Depot Pezenas', recipient: 'Atelier Lumi', street: '1 rue du Port', postalCode: '34120', city: 'Pezenas',
          countryCode: 'FR', note: 'Code 4711', //
        ),
      ),
    ).draft;
    expect(address.recipient, company, reason: 'the name of the customer everywhere else');
    expect((address.note, address.phone, address.countryCode), ('', '', 'FR'));
    expect([address.label, address.street, address.postalCode, address.city].join(' '), isNot(matches('Pezenas|Port|34120')));

    final contact = recordingCustomerContact(
      const CustomerContact(id: 'k-1', subjectId: 'c-1', name: 'Colette Marchand', email: 'colette@lumi.example', note: 'Loyer'),
    );
    expect(contact.name, recordingName('k-1', 'Colette Marchand'));
    expect((contact.note, contact.phone), ('', ''));
    expect(contact.email, isNot(contains('lumi')));
    expect(recordingAccessAccount('c-1', 'colette@lumi.example'), isNot(contains('lumi')));
    expect(recordingAccessAccount('c-1', ''), '');
  });

  test('showing an invented customer again changes nothing', () {
    final once = recordingBillingParty(_lumi);
    expect(once.displayName, company);
    expect(recordingBillingParty(once).draft.toString(), once.draft.toString());
    expect(recordingBillingParty(once).displayName, company);
    expect(recordingBillingParty(_hugo).displayName, person);
  });

  testWidgets('not recording: the list, the record and the form read as entered and can be saved', (tester) async {
    await open(tester, recording: false);
    expect(find.text('Pezenas'), findsWidgets);
    await tap(tester, find.text('Atelier Lumi'));
    await tap(tester, _keyed('billing-customer-edit'));
    expect(_keyed('billing-customer-read-only'), findsNothing);
    expect(_keyed('billing-customer-save'), findsOneWidget);
    expect(find.widgetWithText(TextField, 'Atelier Lumi'), findsWidgets);
  });
}
