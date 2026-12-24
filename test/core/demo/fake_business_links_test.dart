// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of the opposite link, on the two stores alone: whose agreement counts, and which record may take it.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/data/fake_business_links.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:flutter_test/flutter_test.dart';

BusinessCard _cardOf(String id) => BusinessCard(
  legalName: 'Business $id',
  street: 'Street $id',
  postalCode: '',
  city: '',
  countryCode: 'DE',
  vatId: 'DE $id',
  legalId: '',
  currency: 'EUR',
  chargesVat: true,
);

void main() {
  const names = {'a': 'Asker', 'b': 'Decider', 'c': 'Third'};
  late FakeBillingPartyLinkRepository customers;
  late FakePartyLinkRepository suppliers;
  late FakeBusinessLinkRepository pair;
  late Map<String, String> supplierNames;
  late List<String> told;
  // the details the last new record was made from
  BusinessCard? made;
  late bool askerIsAdmin, mayManage;
  // which side the signed-in person manages: an end by the other one takes the agreement back
  late String side;

  setUp(() {
    askerIsAdmin = mayManage = true;
    side = 'b';
    supplierNames = {'s1': 'Old name'};
    told = [];
    customers = FakeBillingPartyLinkRepository(businesses: names)..customerNames.addAll({'m1': 'One', 'm2': 'Two'});
    suppliers = FakePartyLinkRepository(
      businesses: names,
      useCode: customers.useCode,
      mayManage: (id, _) => id == side,
    )..nameOf = (id) => supplierNames[id];
    FakeLinkRecords records(Map<String, String> kept) => FakeLinkRecords(
      mayManage: (_) => mayManage,
      nameOf: (_, id) => kept[id],
      taxIds: (_) => {for (final id in kept.keys) id: 'DE a'},
      create: (_, card) async {
        made = card;
        kept['new'] = card.legalName;
        return 'new';
      },
    );
    pair = FakeBusinessLinkRepository(
      customerLinks: customers,
      supplierLinks: suppliers,
      customers: records({}),
      suppliers: records(supplierNames),
      cardOf: _cardOf,
      businessOfCode: customers.businessOfCode,
      mayRead: (_, {required customer}) => true,
      mayPurchase: (_) => mayManage,
      send: (id, body) async => 'conversation-$id',
      rentals: (_, _) => [
        LinkedRental(place: 'Salle', from: DateTime(2027), until: DateTime(2027, 1, 2), chargeCents: 6000, currency: 'EUR'),
      ],
    );
    customers
      ..mirrorOf = pair.mirrorCustomer
      ..matchOf = pair.matchSupplier
      ..whoAsks = ((id) async => (memberId: 'member-$id', admin: askerIsAdmin));
    suppliers
      ..mirrorOf = pair.mirrorSupplier
      ..onAnswered = ((a) => told.add('${a.asker} ${a.linkId} ${a.subjectKind}'));
  });

  var n = 0;
  Future<String> ask(String customer) async {
    final code = (await customers.makeCode('b', 'code-${++n}')).text!;
    return (await customers.request('a', customer, code, 'ask-$n')).id;
  }

  Future<String> askBack(String target) async {
    final code = (await customers.makeCode(target, 'code-${++n}')).text!;
    return (await suppliers.request('b', PartyLinkKind.supplier, 's1', code, 'back-$n')).id;
  }

  Future<MirrorOutcome> take(String link) =>
      customers.decide(link, accept: true, mirror: const MirrorChoice.record('s1'));

  test('a refusal by the asking business counts after it asked, not before', () async {
    final before = await askBack('a');
    await suppliers.decide(before, accept: false);
    expect((await take(await ask('m1'))).state, MirrorState.linked);
    for (final l in pair.supplierLinks.rows.toList()) {
      if (l.state == BillingPartyLinkState.confirmed) await suppliers.revoke(l.id);
    }
    final link = await ask('m2');
    await suppliers.decide(await askBack('a'), accept: false);
    expect((await take(link)).reason, MirrorReason.ended);
  });

  test('an end by the asking business counts the same', () async {
    final link = await ask('m1');
    final back = await askBack('a');
    side = 'nobody';
    await suppliers.revoke(back);
    expect((await take(link)).reason, MirrorReason.ended);
  });

  test('who asked and is no admin leaves the opposite link asked', () async {
    askerIsAdmin = false;
    final answer = await take(await ask('m1'));
    expect(answer.state, MirrorState.asked);
    expect((await suppliers.askedOf('a')).single.state, BillingPartyLinkState.requested);
  });

  test('a new record has the details once the asking business agrees, before that its name alone', () async {
    final asked = await ask('m1');
    askerIsAdmin = false;
    final link = await ask('m2');
    final proposed = {for (final l in await customers.askedOf('b')) l.id: l.match?.id};
    expect(proposed, {asked: 's1', link: null}, reason: 'an own record is proposed only when an admin asked');
    final answer = await customers.decide(link, accept: true, mirror: const MirrorChoice.newRecord());
    expect(answer.state, MirrorState.asked, reason: 'a tax number that is taken is not told');
    expect([made?.legalName, made?.street, made?.vatId, made?.countryCode], ['Business a', '', '', '']);
  });

  test('a record linked to another business is neither proposed nor taken', () async {
    final link = await ask('m1');
    expect((await customers.askedOf('b')).single.match, (id: 's1', name: 'Old name', business: 'Business a'));
    await askBack('c');
    expect((await customers.askedOf('b')).single.match, isNull);
    expect((await take(link)).reason, MirrorReason.linkedElsewhere);
  });

  test('without the right, or with a tax number that is taken, nothing is made', () async {
    final link = await ask('m1');
    mayManage = false;
    expect((await customers.decide(link, accept: true, mirror: const MirrorChoice.newRecord())).reason, MirrorReason.right);
    mayManage = true;
    expect((await customers.decide(link, accept: true, mirror: const MirrorChoice.newRecord())).reason, MirrorReason.taxIdTaken);
    expect(supplierNames.keys, ['s1']);
  });

  test('an opposite link made later is told to the asking business once', () async {
    final link = await ask('m1');
    await customers.decide(link, accept: true);
    final id = (await take(link)).linkId;
    await take(link);
    expect(told, ['a $id opposite']);
  });

  test('a linked customer reads its rentals until the link ends', () async {
    final link = await ask('m1');
    expect(await pair.rentalsOf('b'), isEmpty);
    await customers.decide(link, accept: true);
    expect((await pair.rentalsOf('b')).single.rentals.single.chargeCents, 6000);
    expect(await pair.rentalsOf('c'), isEmpty);
    await customers.revoke(link);
    expect(await pair.rentalsOf('b'), isEmpty);
    mayManage = false;
    await expectLater(pair.rentalsOf('b'), throwsA(isA<BillingPartyLinkRefusal>()));
  });
}
