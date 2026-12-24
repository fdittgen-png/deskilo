// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's businesses linked in both directions: one decision makes the opposite link in the visitor's own suppliers
// or customers, the asking business is told the answer once, and a confirmed link gives the other's details.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../data/demo_customers_domain.dart';
import '../data/fake_billing_customers.dart';
import '../data/fake_business_links.dart';
import '../data/supplier_repository.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../demo_spaces.dart';
import 'demo_freelancer_notices.dart';
import 'demo_freelancer_seed.dart';
import 'demo_party_link_seed.dart';
import 'demo_practice_seed.dart' show demoPracticeSpace;

final _sessions = Expando<FakeBusinessLinkRepository>('business links');

/// The two kinds of links of [fixture] as one relation: one set for the session, wired once.
FakeBusinessLinkRepository demoBusinessLinks(DemoFixture fixture) => _sessions[fixture] ??= _wire(fixture);

FakeBusinessLinkRepository _wire(DemoFixture fixture) {
  final customerLinks = demoBillingPartyLinks(fixture);
  final supplierLinks = demoPartyLinks(fixture, _suppliersOf(fixture, demoFirstSpaceId)!);
  final links = FakeBusinessLinkRepository(
    customerLinks: customerLinks,
    supplierLinks: supplierLinks,
    customers: _customerRecords(fixture),
    suppliers: _supplierRecords(fixture),
    cardOf: (id) => _cardOf(fixture, id),
    businessOfCode: customerLinks.businessOfCode,
    mayRead: (id, {required customer}) async {
      for (final right in customer ? _customerReaders : const ['managePurchases']) {
        if (await demoHoldsRight(fixture, id, right)) return true;
      }
      return false;
    },
    mayPurchase: (id) => demoHoldsRight(fixture, id, 'managePurchases'),
    send: (id, body) => _writeTo(fixture, id, body),
  );
  customerLinks
    ..mirrorOf = links.mirrorCustomer
    ..whoAsks = ((id) => _whoAsks(fixture, id))
    ..matchOf = links.matchSupplier
    ..onAnswered = ((answer) => demoTellLinkAnswered(fixture, answer, 'billing_party_link_requested'));
  supplierLinks
    ..mirrorOf = links.mirrorSupplier
    ..whoAsks = ((id) => _whoAsks(fixture, id))
    ..matchOf = links.matchCustomer
    ..onAnswered = ((answer) => demoTellLinkAnswered(fixture, answer, 'party_link_requested'));
  return links;
}

/// The billing customers of the Demo's businesses, as a link needs them.
FakeLinkRecords _customerRecords(DemoFixture fixture) {
  List<BillingParty> of(String id) => _customersOf(fixture, id)?.of(id) ?? const [];
  return FakeLinkRecords(
    mayManage: (id) => demoHoldsRight(fixture, id, 'manageBillingCustomers'),
    nameOf: (id, record) => of(id).where((c) => c.subjectId == record).firstOrNull?.displayName,
    taxIds: (id) => {for (final c in of(id)) c.subjectId: c.draft.vatId},
    create: (id, card) => _customersOf(fixture, id)!.create(
      id,
      BillingPartyDraft(
        company: card.legalName,
        street: card.street,
        postalCode: card.postalCode,
        city: card.city,
        countryCode: card.countryCode,
        vatId: card.vatId,
        legalId: card.legalId,
      ),
      requestId: 'linked-${card.legalName}-${of(id).length}',
    ),
  );
}

/// The suppliers of the Demo's businesses, as a link needs them.
FakeLinkRecords _supplierRecords(DemoFixture fixture) {
  Iterable<Supplier> of(String id) => _suppliersOf(fixture, id)?.suppliers ?? const [];
  return FakeLinkRecords(
    mayManage: (id) => demoHoldsRight(fixture, id, 'managePurchases'),
    nameOf: (id, record) => of(id).where((s) => s.id == record).firstOrNull?.name,
    taxIds: (id) => {for (final s in of(id)) s.id: s.taxIdentifier},
    create: (id, card) => _suppliersOf(fixture, id)!.save(
      id,
      SupplierDraft(
        name: card.legalName,
        taxId: card.vatId,
        street: card.street,
        postalCode: card.postalCode,
        city: card.city,
        countryCode: card.countryCode,
      ),
    ),
  );
}

/// Who reads a billing customer, as the server says.
const _customerReaders = ['manageBillingCustomers', 'issueInvoices', 'viewFinances'];

/// The billing customers of a Demo business; null for a business the Demo does not keep.
FakeBillingCustomerRepository? _customersOf(DemoFixture fixture, String id) {
  final key = DemoSpaceKey.values.where((k) => k.id == id).firstOrNull;
  return key == null ? null : fixture.stores.at(key).billingCustomers;
}

/// The suppliers of a Demo business; null for a business the Demo does not keep.
FakeSupplierRepository? _suppliersOf(DemoFixture fixture, String id) {
  final key = DemoSpaceKey.values.where((k) => k.id == id).firstOrNull;
  return key == null ? null : fixture.stores.at(key).buying.suppliers;
}

/// What a Demo business prints about itself, as business_card_v1 answers it.
BusinessCard _cardOf(DemoFixture fixture, String id) {
  final w = [
    ...fixture.workspaces.workspaces,
    demoFreelancerSpace(),
    demoPracticeSpace(),
  ].firstWhere((w) => w.id == id);
  return BusinessCard(
    legalName: w.name,
    street: w.street.isNotEmpty ? w.street : w.address,
    postalCode: w.postalCode,
    city: w.city,
    countryCode: w.countryCode,
    vatId: w.vatId,
    legalId: w.legalId,
    currency: w.currencyCode,
    chargesVat: w.vatRegime == 'vat_registered',
  );
}

/// The visitor as who asks for a link of a business; null where they are no member.
Future<FakeAsker?> _whoAsks(DemoFixture fixture, String id) async {
  final me = (await fixture.workspaces.fetchMyMembers()).where((m) => m.workspaceId == id).firstOrNull;
  return me == null ? null : (memberId: me.id, admin: me.isAdmin || me.isOwner);
}

/// Writes [body] to the person of the business [id] who agreed to the link. A first message opens the conversation, which
/// then stands among the person's messages under the name of that business.
Future<String> _writeTo(DemoFixture fixture, String id, String body) {
  final person = 'demo-business-$id';
  final rows = fixture.messenger.inboxRows;
  if (!rows.any((r) => r['peer_id'] == person)) {
    rows.add({
      'context_kind': 'account',
      'context_id': person,
      'title': _cardOf(fixture, id).legalName,
      'last_body': body,
      'last_at': DateTime.now().toUtc().toIso8601String(),
      'unread': 0,
      'peer_id': person,
    });
  }
  return fixture.messenger.sendAccountMessage(person, body);
}
