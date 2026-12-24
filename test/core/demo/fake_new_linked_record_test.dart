// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new customer or supplier from a code, in the Demo, with the rules of link_new_record_by_code_v1: only the name is
// known, the code is used up once, and a refusal leaves neither a record nor a used code.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/data/fake_business_links.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_business_link_seed.dart';
import 'package:deskilo/core/demo/seed/demo_freelancer_seed.dart' show demoBillingPartyLinks;
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/business_link_commands.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every detail a business prints, so that a detail too many on a record is seen.
BusinessCard _cardOf(String id) => BusinessCard(
  legalName: 'Business $id',
  street: 'Street 1',
  postalCode: '10115',
  city: 'Berlin',
  countryCode: 'DE',
  vatId: 'DE $id',
  legalId: 'HRB 1',
  currency: 'EUR',
  chargesVat: true,
);

/// A refusal of that [kind].
Matcher _refused(BillingPartyLinkRefusalKind kind) =>
    throwsA(isA<BillingPartyLinkRefusal>().having((r) => r.kind, 'kind', kind));

void main() {
  const names = {'a': 'Asker', 'b': 'Other', 'c': 'Third'};
  late FakeBillingPartyLinkRepository customerLinks;
  late FakePartyLinkRepository supplierLinks;
  late FakeBusinessLinkRepository links;
  late Map<NewLinkedRecordKind, Map<String, BusinessCard>> kept;
  late bool mayManage;
  late DateTime now;
  var n = 0;

  setUp(() {
    mayManage = true;
    now = DateTime.utc(2027);
    kept = {for (final kind in NewLinkedRecordKind.values) kind: {}};
    customerLinks = FakeBillingPartyLinkRepository(businesses: names, clock: () => now);
    supplierLinks = FakePartyLinkRepository(businesses: names, useCode: customerLinks.useCode, clock: () => now);
    FakeLinkRecords records(NewLinkedRecordKind kind) => FakeLinkRecords(
      mayManage: (_) => mayManage,
      nameOf: (_, id) => kept[kind]![id]?.legalName,
      taxIds: (_) => const {},
      create: (_, card) async {
        final id = '${kind.wire}-${kept[kind]!.length + 1}';
        kept[kind]![id] = card;
        return id;
      },
    );
    links = FakeBusinessLinkRepository(
      customerLinks: customerLinks,
      supplierLinks: supplierLinks,
      customers: records(NewLinkedRecordKind.customer),
      suppliers: records(NewLinkedRecordKind.supplier),
      cardOf: _cardOf,
      businessOfCode: customerLinks.businessOfCode,
      mayRead: (_, {required customer}) => true,
      mayPurchase: (_) => true,
      send: (id, body) async => 'conversation-$id',
    );
  });

  Future<String> codeOf(String business) async => (await customerLinks.makeCode(business, 'code-${++n}')).text!;

  Future<bool> unused(String business) async =>
      (await customerLinks.codesOf(business)).first.stateAt(now) == BillingPartyLinkCodeState.open;

  Iterable<FakeLinkRow> asked(NewLinkedRecordKind kind) =>
      (kind == NewLinkedRecordKind.customer ? customerLinks.rows : supplierLinks.rows).where((l) => l.mine == 'a');

  for (final kind in NewLinkedRecordKind.values) {
    test('a code makes a ${kind.wire} with the name alone, and asks for its link', () async {
      final code = await codeOf('b');
      final made = await links.newRecord('a', kind, code, 'request');
      expect((made.name, made.state, made.replayed), ('Business b', BillingPartyLinkState.requested, false));
      final card = kept[kind]!.values.single;
      expect(card.legalName, 'Business b');
      expect([card.street, card.postalCode, card.city, card.countryCode, card.vatId, card.legalId].join(), isEmpty);
      final link = asked(kind).single;
      expect((link.id, link.recordId, link.other), (made.linkId, made.recordId, 'b'));
      expect(await unused('b'), isFalse);
      await expectLater(links.card(made.linkId), _refused(BillingPartyLinkRefusalKind.unknown));

      final again = await links.newRecord('a', kind, code, 'request');
      expect((again.recordId, again.linkId, again.replayed), (made.recordId, made.linkId, true));
      await expectLater(
        links.newRecord('a', kind, await codeOf('b'), 'request'),
        _refused(BillingPartyLinkRefusalKind.conflict),
      );
      await expectLater(
        links.newRecord('a', kind, code, 'other request'),
        _refused(BillingPartyLinkRefusalKind.unknownBusiness),
      );
      expect((kept[kind]!.length, asked(kind).length), (1, 1));
    });

    test('a ${kind.wire} already linked to that business is the answer, and the code stays unused', () async {
      final made = await links.newRecord('a', kind, await codeOf('b'), 'request');
      final second = await links.newRecord('a', kind, await codeOf('b'), 'second');
      expect((second.recordId, second.linkId, second.replayed), (made.recordId, made.linkId, true));
      expect((kept[kind]!.length, await unused('b')), (1, true));
      await switch (kind) {
        NewLinkedRecordKind.customer => customerLinks.revoke(made.linkId),
        NewLinkedRecordKind.supplier => supplierLinks.revoke(made.linkId),
      };
      final third = await links.newRecord('a', kind, await codeOf('b'), 'third');
      expect((third.recordId == made.recordId, third.replayed), (false, false));
    });

    test('a refused code leaves no ${kind.wire} and stays unused', () async {
      Future<void> refused(String code, BillingPartyLinkRefusalKind why) =>
          expectLater(links.newRecord('a', kind, code, 'request-${++n}'), _refused(why));
      await refused('AAAAA-AAAAA', BillingPartyLinkRefusalKind.unknownBusiness);
      await refused(await codeOf('a'), BillingPartyLinkRefusalKind.unknownBusiness);
      expect(await unused('a'), isTrue);
      final code = await codeOf('b');
      mayManage = false;
      await refused(code, BillingPartyLinkRefusalKind.notAllowed);
      expect(await unused('b'), isTrue);
      mayManage = true;
      now = now.add(const Duration(days: 60));
      await refused(code, BillingPartyLinkRefusalKind.unknownBusiness);
      expect((kept[kind]!.length, asked(kind).length), (0, 0));
    });
  }

  test('a text that is no code is refused before anything is asked', () async {
    final commands = BusinessLinkCommands(links);
    final answer = await commands.newRecord('a', NewLinkedRecordKind.supplier, 'hello', 'request');
    expect(
      billingPartyLinkRefusalKindOf((answer as CommandRefused).refusal),
      BillingPartyLinkRefusalKind.unknownBusiness,
    );
    final code = (await codeOf('b')).toLowerCase();
    expect(await commands.newRecord('a', NewLinkedRecordKind.supplier, code, 'request'), isA<CommandDone<NewLinkedRecord>>());
  });

  test('the Demo\'s Bruno makes a customer and a supplier from codes of the practice', () async {
    final fixture = DemoFixture.build();
    final pair = demoBusinessLinks(fixture);
    final codes = demoBillingPartyLinks(fixture);
    fixture.becomePersona(DemoPersona.owner);
    final first = (await codes.makeCode(demoPracticeSpaceId, 'one')).text!;
    final second = (await codes.makeCode(demoPracticeSpaceId, 'two')).text!;
    fixture.becomePersona(DemoPersona.member);
    final stores = fixture.stores.at(DemoSpaceKey.freelancer);
    final customer = await pair.newRecord(demoFreelancerSpaceId, NewLinkedRecordKind.customer, first, 'new-customer');
    expect(stores.billingCustomers.of(demoFreelancerSpaceId).map((c) => c.subjectId), contains(customer.recordId));
    final supplier = await pair.newRecord(demoFreelancerSpaceId, NewLinkedRecordKind.supplier, second, 'new-supplier');
    expect(stores.buying.suppliers.suppliers.singleWhere((s) => s.id == supplier.recordId).name, supplier.name);
  });
}
