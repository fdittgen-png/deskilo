// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The names the pages of money read while the app is being filmed. The pages show what these reads answer, so each read
// is asked once with recording mode on, where no true name may come back, and once with it off, where it must. What is
// no page asks the reads "as sent", which answer the server's own words in both cases.
//
// Covered here: the billing customers, with and without the one-time ones, and the suppliers.
// Covered elsewhere: the page of the billing customers (billing_customers_recording_test), the bank movements
// (bank/bank_lines_recording_test).
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/privacy/recording_privacy.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/recorded_suppliers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderListenable;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';

/// A customer known by the name of a company.
const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 1,
  draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
);

/// A supplier with everything it can be found by.
const _papier = Supplier(
  id: 's-1',
  number: 'F0001',
  name: 'Papeterie Marchand',
  taxIdEntered: 'FR 40 303 265 045',
  taxIdentifier: 'FR40303265045',
  street: '1 rue du Port',
  postalCode: '34120',
  city: 'Pezenas',
  countryCode: 'FR',
  contact: 'colette@marchand.example',
);

/// The suppliers of one business, [links] saying who of them is a person of it.
class _Suppliers extends FakeSupplierRepository {
  _Suppliers({this.links = const []});

  final List<SupplierPartyMember> links;

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async => const [_papier];

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async => links;
}

/// Every text of [s] that can name somebody.
String _words(Supplier s) =>
    [s.name, s.taxIdEntered, s.taxIdentifier, s.street, s.postalCode, s.city, s.contact].join('|');

void main() {
  /// The reads of money over one customer and one supplier, filmed or not.
  ProviderContainer open({required bool recording, List<SupplierPartyMember> links = const []}) {
    final container = ProviderContainer(
      overrides: [
        recordingPrivacyProvider.overrideWithValue(recording),
        billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()..seed(_ws, _lumi)),
        supplierRepositoryProvider.overrideWithValue(_Suppliers(links: links)),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  /// What [provider] answers while somebody listens to it.
  Future<T> read<T>(ProviderContainer c, ProviderListenable<AsyncValue<T>> provider, ProviderListenable<Future<T>> future) {
    c.listen(provider, (_, _) {});
    return c.read(future);
  }

  group('billing customers', () {
    final lists = {
      'the choice of customers': billingCustomersProvider(_ws),
      'the list with the one-time customers': billingCustomersWithOneTimeProvider(_ws),
    };
    for (final MapEntry(key: name, value: provider) in lists.entries) {
      test('$name is invented while filming and true otherwise', () async {
        final filmed = (await read(open(recording: true), provider, provider.future)).single;
        expect(filmed.displayName, recordingName('c-1', 'Atelier Lumi'));
        expect(filmed.draft.city, isNot('Pezenas'));
        final plain = (await read(open(recording: false), provider, provider.future)).single;
        expect(plain.displayName, 'Atelier Lumi');
      });
    }

    test('a printed document reads the true customer in both cases', () async {
      for (final recording in [true, false]) {
        final sent = billingCustomersAsSentProvider((workspaceId: _ws, oneTime: true));
        final party = (await read(open(recording: recording), sent, sent.future)).single;
        expect(party.displayName, 'Atelier Lumi', reason: 'recording: $recording');
      }
    });
  });

  group('suppliers', () {
    final shown = suppliersProvider(_ws);
    final sent = suppliersAsSentProvider(_ws);

    test('the list is invented while filming and true otherwise', () async {
      final filmed = (await read(open(recording: true), shown, shown.future)).single;
      expect(filmed.name, recordingName('s-1', _papier.name));
      for (final word in ['Marchand', '303', 'Port', '34120', 'Pezenas', 'colette']) {
        expect(_words(filmed), isNot(contains(word)));
      }
      expect((filmed.id, filmed.number, filmed.countryCode), ('s-1', 'F0001', 'FR'));
      final plain = (await read(open(recording: false), shown, shown.future)).single;
      expect(plain, same(_papier));
    });

    test('a supplier who is a customer too has one invented name', () async {
      const links = [SupplierPartyMember(supplierId: 's-1', personId: 'p-1', memberId: 'c-1')];
      final c = open(recording: true, links: links);
      final supplier = (await read(c, shown, shown.future)).single;
      final customers = billingCustomersProvider(_ws);
      expect(supplier.name, (await read(c, customers, customers.future)).single.displayName);
    });

    test('an order that is printed and an export read the true supplier in both cases', () async {
      for (final recording in [true, false]) {
        final supplier = (await read(open(recording: recording), sent, sent.future)).single;
        expect(supplier, same(_papier), reason: 'recording: $recording');
      }
    });

    testWidgets('their page shows the invented name, and the form that would save it does not open', (tester) async {
      await pumpApp(
        tester,
        const Scaffold(body: SuppliersView(workspaceId: _ws)),
        size: const Size(1400, 2600),
        overrides: [
          ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
          recordingPrivacyProvider.overrideWithValue(true),
          supplierRepositoryProvider.overrideWithValue(_Suppliers()),
        ],
      );
      await tester.pumpAndSettle();
      expect(find.textContaining(recordingName('s-1', _papier.name)), findsWidgets);
      expect(find.textContaining('Marchand'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('supplier-edit-s-1')));
      await tester.pumpAndSettle();
      expect(find.text(AppLocalizationsEn().recordingPrivacyWriteRefused), findsOneWidget);
      expect(find.byType(EditableText), findsNothing, reason: 'no form stands open');
    });

    test('a link without a member leaves the supplier under its own key', () {
      expect(recordingSupplierKeys(const [SupplierPartyMember(supplierId: 's-1', personId: 'p-1')]), isEmpty);
    });
  });
}
