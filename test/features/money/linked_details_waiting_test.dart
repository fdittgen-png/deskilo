// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A document for a linked business whose record has no more than the name: the page says so, shows what the business
// states, and takes it over in one tap. A record with an address, a link not confirmed and a save that fails.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/presentation/widgets/linked_details_waiting.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// What the linked business states about itself.
class _Links extends Fake implements BusinessLinkRepository {
  @override
  Future<BusinessCard> card(String linkId) async => const BusinessCard(
    legalName: 'Agence Numa', street: '12 rue des Arts', postalCode: '34000', city: 'Montpellier', countryCode: 'FR',
    vatId: '', legalId: '123456782', currency: 'EUR', chargesVat: true,
  );
}

/// The link of the customer, in [state].
class _CustomerLinks extends FakeBillingPartyLinkRepository {
  _CustomerLinks(this.state) : super(businesses: const {});

  final BillingPartyLinkState state;

  @override
  Future<List<BillingPartyLink>> linksOf(String workspaceId) async => [
    BillingPartyLink(
      id: 'link-1', subjectId: 'numa', targetWorkspaceId: 'ws-numa', business: 'Agence Numa', state: state,
      requestedAt: DateTime.utc(2027), decidedAt: DateTime.utc(2027, 1, 2),
    ),
  ];
}

/// One customer, whose record a save changes; [refuses] fails it.
class _Customers extends Fake implements BillingCustomerRepository {
  _Customers(this.draft, {this.refuses = false});

  BillingPartyDraft draft;
  final bool refuses;

  @override
  Future<List<BillingParty>> fetch(String workspaceId, {bool includeOneTime = false}) async => [
    BillingParty(subjectId: 'numa', revision: 1, draft: draft),
  ];

  @override
  Future<BillingParty> save(
    String workspaceId,
    String subjectId,
    BillingPartyDraft draft, {
    required int expectedRevision,
    String? capacity,
  }) async {
    if (refuses) throw StateError('not saved');
    return BillingParty(subjectId: subjectId, revision: expectedRevision + 1, draft: this.draft = draft);
  }
}

/// Draws the notice of a document for the customer of [customers]; [taken] is called after its details were saved.
Future<void> _pump(
  WidgetTester tester,
  _Customers customers, {
  BillingPartyLinkState state = BillingPartyLinkState.confirmed,
  VoidCallback? taken,
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: LinkedDetailsWaiting(workspaceId: 'ws-1', subjectId: 'numa', onTaken: taken ?? () {}),
      ),
    ),
    size: const Size(390, 1200),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      businessLinkRepositoryProvider.overrideWithValue(_Links()),
      billingPartyLinkRepositoryProvider.overrideWithValue(_CustomerLinks(state)),
    ],
  );
  await tester.pumpAndSettle();
}

final _notice = find.byKey(const ValueKey('linked-details-waiting'));
final _use = find.byKey(const ValueKey('linked-details-use'));

void main() {
  testWidgets('a name without an address is warned about, and one tap takes the details over', (tester) async {
    final customers = _Customers(const BillingPartyDraft(company: 'Agence Numa'));
    var told = 0;
    await _pump(tester, customers, taken: () => told++);
    expect(_notice, findsOneWidget);
    expect(find.textContaining('carry the name only'), findsOneWidget);

    await tester.tap(_use);
    await tester.pumpAndSettle();

    expect((customers.draft.street, customers.draft.postalCode, customers.draft.city), ('12 rue des Arts', '34000', 'Montpellier'));
    expect(customers.draft.legalId, '123456782');
    expect(told, 1);
    expect(_notice, findsNothing);
  });

  testWidgets('a record with an address is not warned about', (tester) async {
    await _pump(
      tester,
      _Customers(const BillingPartyDraft(company: 'Agence Numa', street: '1 quai Sud', postalCode: '34000', city: 'Sète')),
    );
    expect(_notice, findsNothing);
  });

  testWidgets('a business that has not agreed yet is not warned about', (tester) async {
    await _pump(
      tester,
      _Customers(const BillingPartyDraft(company: 'Agence Numa')),
      state: BillingPartyLinkState.requested,
    );
    expect(_notice, findsNothing);
  });

  testWidgets('a save that fails says so and keeps the offer', (tester) async {
    var told = 0;
    await _pump(tester, _Customers(const BillingPartyDraft(company: 'Agence Numa'), refuses: true), taken: () => told++);
    await tester.tap(_use);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('linked-details-problem')), findsOneWidget);
    expect(_use, findsOneWidget);
    expect(told, 0);
  });
}
