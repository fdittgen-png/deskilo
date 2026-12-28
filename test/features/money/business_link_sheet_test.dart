// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Confirming a link another business asked, on the page of a person: the question with its preset choice, what the
// decision sends, and the sentence for everything that can come of it; then the card on the record, where the details of
// the linked business stand beside the record's own and "Use theirs" saves them.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/domain/supplier_saved_values.dart';
import 'package:deskilo/features/money/presentation/screens/customer_links_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_customer_record.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_party_link_texts.dart';
import 'package:deskilo/features/money/presentation/widgets/business_link_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/providers/member_display_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/record_row_action.dart';

final _en = AppLocalizationsEn();
final _day = DateTime.utc(2026, 12, 22);

const _plume = Supplier(
  id: 's-plume',
  number: '7',
  name: 'Plume SARL',
  taxIdEntered: 'FR 11 222',
  street: '1 rue Vieille',
  postalCode: '69001',
  city: 'Lyon',
  countryCode: 'FR',
  subdivision: 'ARA',
);
const _nord = Supplier(id: 's-nord', number: '8', name: 'Nord Papier');

const _card = BusinessCard(
  legalName: 'Atelier Plume',
  street: '1 rue Vieille',
  postalCode: '34000',
  city: 'Montpellier',
  countryCode: 'FR',
  vatId: 'FR11222',
  legalId: '',
  currency: 'EUR',
  chargesVat: true,
);

/// The requests of a seller, answered with [answer]; every choice sent is kept in [sent].
class _Asked extends FakeBillingPartyLinkRepository {
  _Asked({this.match, this.answer = MirrorOutcome.none, this.refusal}) : super(businesses: const {});

  final LinkMatch? match;
  MirrorOutcome answer;
  BillingPartyLinkRefusal? refusal;
  final List<String> sent = [];

  @override
  Future<List<AskedBillingPartyLink>> askedOf(String workspaceId) async => [
    AskedBillingPartyLink(
      id: 'link-1',
      seller: 'Atelier Plume',
      customer: 'Studio Soleil',
      state: BillingPartyLinkState.requested,
      requestedAt: _day,
      match: match,
    ),
  ];

  @override
  Future<MirrorOutcome> decide(String linkId, {required bool accept, MirrorChoice mirror = const MirrorChoice.none()}) async {
    if (refusal case final no?) throw no;
    sent.add(mirror.wire);
    return answer;
  }
}

/// The links of this business's suppliers, and one that a buyer asked of it.
class _Party extends FakePartyLinkRepository {
  _Party({this.links = const [], this.answer = MirrorOutcome.none})
    : super(businesses: const {}, useCode: (_, _) => throw UnimplementedError());

  final List<PartyLink> links;
  final MirrorOutcome answer;
  final List<String> sent = [];

  @override
  Future<List<PartyLink>> linksOf(String workspaceId, PartyLinkKind kind) async => links;

  @override
  Future<List<AskedPartyLink>> askedOf(String workspaceId) async => [
    for (final kind in PartyLinkKind.values)
      AskedPartyLink(
        id: 'asked-${kind.name}',
        kind: kind,
        host: 'Agence Numa',
        subject: 'Studio Soleil',
        state: BillingPartyLinkState.requested,
        requestedAt: _day,
      ),
  ];

  @override
  Future<MirrorOutcome> decide(String linkId, {required bool accept, MirrorChoice mirror = const MirrorChoice.none()}) async {
    sent.add('$linkId:${mirror.wire}');
    return answer;
  }
}

/// The suppliers of the Demo, where a colleague changes [_plume] by [between] once the takeover has read it and before it saves.
class _ColleagueBetween extends FakeSupplierRepository {
  _ColleagueBetween(this.between) {
    suppliers.upsert(_plume);
  }

  final Map<String, Object?> between;
  var _changed = false;

  @override
  Future<String> save(String workspaceId, SupplierDraft entered) async {
    if (!_changed) {
      _changed = true;
      await super.save(workspaceId, supplierDraftWith(SupplierDraft.of(_plume), between));
      notes['s-plume'] = {for (final column in between.keys) column: (at: _day, by: 'Ada')};
    }
    return super.save(workspaceId, entered);
  }
}

/// The suppliers of this business; a save is kept in [saved] and read back.
class _Suppliers extends Fake implements SupplierRepository {
  List<Supplier> all = [_plume, _nord];
  final List<SupplierDraft> saved = [];

  @override
  Future<List<SupplierPartyMember>> fetchPartyMembers(String workspaceId) async => const [];

  @override
  Future<List<Supplier>> fetchSuppliers(String workspaceId) async => all;

  @override
  Future<String> save(String workspaceId, SupplierDraft d) async {
    saved.add(d);
    all = [
      Supplier(
        id: d.id!, number: d.number, name: d.name, taxIdEntered: d.taxId, street: d.street,
        postalCode: d.postalCode, city: d.city, countryCode: d.countryCode, subdivision: d.subdivision,
      ),
      _nord,
    ];
    return d.id!;
  }
}

/// The details of the linked business; [failing] until it is taken away.
class _Cards extends Fake implements BusinessLinkRepository {
  bool failing = false;
  int reads = 0;

  @override
  Future<BusinessCard> card(String linkId) async {
    reads++;
    if (failing) throw const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknown);
    return _card;
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Frames for an answer, the reread it causes and a route's transition.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await _frames(tester);
}

/// Opens the links page in a window [width] wide.
Future<void> _page(
  WidgetTester tester,
  _Asked asked, {
  double width = 390,
  double? textScale,
  _Party? party,
  bool mayAdd = true,
  List<Override> more = const [],
}) async {
  await pumpApp(
    tester,
    const CustomerLinksScreen(),
    size: Size(width, 1200),
    textScale: textScale,
    overrides: [
      ...standardTestOverrides(partyLinks: party ?? _Party()),
      billingPartyLinkRepositoryProvider.overrideWithValue(asked),
      supplierRepositoryProvider.overrideWithValue(_Suppliers()),
      mayManagePurchasesProvider.overrideWithValue(mayAdd),
      mayManageBillingCustomersProvider.overrideWithValue(mayAdd),
      ...more,
    ],
  );
  await tester.pumpAndSettle();
}

const LinkMatch _match = (id: 's-plume', name: 'Plume SARL', business: 'Atelier Plume');

PartyLink _confirmed(String subjectId) => PartyLink(
  id: 'link-9',
  kind: PartyLinkKind.supplier,
  subjectId: subjectId,
  targetWorkspaceId: 'ws-plume',
  state: BillingPartyLinkState.confirmed,
  requestedAt: _day,
  decidedAt: _day,
  business: 'Atelier Plume',
);

String _outcome(WidgetTester tester) => tester.widget<Text>(_key('business-link-outcome')).data!;

void main() {
  testWidgets('with large text on a phone, Confirm of a request in the table is in reach', (tester) async {
    await _page(tester, _Asked(match: _match), textScale: 2);
    // the table scrolls inside the page: the first call moves both by the place from before, the second finds the button
    // where it is by then, as a person who scrolls the page after the table
    for (var i = 0; i < 2; i++) {
      await tester.ensureVisible(_key('customer-link-confirm-link-1'));
      await tester.pumpAndSettle();
    }
    expect(_key('customer-link-confirm-link-1').hitTestable(), findsOneWidget);
    await tester.tap(_key('customer-link-confirm-link-1'));
    await _frames(tester);
    expect(_key('business-link-confirm'), findsOneWidget);
  });

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('at $width: the supplier with the same tax number is preset, both names beside each other', (tester) async {
      final asked = _Asked(match: _match, answer: const MirrorOutcome(MirrorState.linked, linkId: 'l', recordId: 's-plume'));
      await _page(tester, asked, width: width);
      await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
      await _frames(tester);
      expect(asked.sent, isEmpty, reason: 'the question comes before the decision');
      expect(find.text(_en.linkedBusinessAskSupplier('Atelier Plume')), findsOneWidget);
      expect(find.text(_en.linkedBusinessMineSupplier('Plume SARL')), findsOneWidget);
      expect(find.text(_en.linkedBusinessTheirName('Atelier Plume')), findsOneWidget);
      expect(_key('task-page'), width == 390 ? findsOneWidget : findsNothing, reason: 'a page on a phone only');
      expect(tester.takeException(), isNull);

      await _tap(tester, 'business-link-confirm');
      expect(asked.sent, ['s-plume']);
      expect(_outcome(tester), contains(_en.linkedBusinessLinkedSupplier));
      expect(find.text(_en.linkedBusinessConfirmed('Atelier Plume')), findsOneWidget);
      expect(_key('business-link-confirm'), findsNothing, reason: 'nothing is left to decide');
    });
  }

  testWidgets('without a match a new supplier is preset, or none is added', (tester) async {
    final asked = _Asked(answer: const MirrorOutcome(MirrorState.made, linkId: 'l', recordId: 'r'));
    await _page(tester, asked);
    await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
    await _frames(tester);
    expect(_key('business-link-match'), findsNothing);
    await _tap(tester, 'business-link-confirm');
    expect(asked.sent, ['new']);
    expect(_outcome(tester), contains(_en.linkedBusinessMadeSupplier('Atelier Plume')));
    await _tap(tester, 'business-link-close');

    asked.answer = MirrorOutcome.none;
    await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
    await _frames(tester);
    await _tap(tester, 'business-link-none');
    await _tap(tester, 'business-link-confirm');
    expect(asked.sent, ['new', 'none']);
    expect(_outcome(tester), contains(_en.linkedBusinessNothing));
  });

  testWidgets('at twice the text size a phone shows the whole question and its buttons', (tester) async {
    final party = _Party(answer: const MirrorOutcome(MirrorState.made, linkId: 'l', recordId: 'c'));
    await _page(tester, _Asked(), textScale: 2, party: party);
    await _tap(tester, 'party-link-confirm-asked-supplier');
    expect(tester.takeException(), isNull, reason: 'nothing overflows');
    for (final key in ['business-link-new', 'business-link-none', 'business-link-confirm']) {
      expect(tester.getSize(_key(key)).height, greaterThanOrEqualTo(48), reason: key);
    }
    await _tap(tester, 'business-link-confirm');
    expect(party.sent, ['asked-supplier:new']);
  });

  testWidgets('another supplier is found by name; a linked one says so and cannot be taken', (tester) async {
    final asked = _Asked(answer: const MirrorOutcome(MirrorState.linked, linkId: 'l', recordId: 's-nord'));
    await _page(tester, asked, party: _Party(links: [_confirmed('s-plume')]));
    await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
    await _frames(tester);
    await _tap(tester, 'business-link-other');
    await _tap(tester, 'business-link-confirm');
    expect(find.text(_en.linkedBusinessPick), findsOneWidget);
    expect(asked.sent, isEmpty);
    await tester.enterText(find.descendant(of: _key('business-link-search'), matching: find.byType(EditableText)), 'p');
    await _frames(tester);
    expect(find.descendant(of: _key('business-link-record-s-plume'), matching: find.text(_en.linkedBusinessTaken)), findsOneWidget);
    await _tap(tester, 'business-link-record-s-plume');
    expect(_key('business-link-found'), findsNothing);
    await _tap(tester, 'business-link-record-s-nord');
    await _tap(tester, 'business-link-confirm');
    expect(asked.sent, ['s-nord']);
  });

  for (final (reason, words) in [
    (MirrorReason.right, _en.linkedBusinessNoRightSupplier),
    (MirrorReason.taxIdTaken, _en.linkedBusinessTaxTaken),
    (MirrorReason.unknownRecord, _en.linkedBusinessUnknown),
    (MirrorReason.ended, _en.linkedBusinessEnded('Atelier Plume')),
    (MirrorReason.linkedElsewhere, _en.linkedBusinessElsewhere),
    (MirrorReason.refused, _en.linkedBusinessRefused),
  ]) {
    testWidgets('not made (${reason.name}) says why, and Confirm again sends another choice', (tester) async {
      final asked = _Asked(answer: MirrorOutcome(MirrorState.notMade, reason: reason));
      await _page(tester, asked);
      await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
      await _frames(tester);
      await _tap(tester, 'business-link-confirm');
      expect(find.text(_en.linkedBusinessConfirmed('Atelier Plume')), findsOneWidget);
      expect(_outcome(tester), words);
      expect(find.text(_en.linkedBusinessAgain), findsOneWidget);
      asked.answer = MirrorOutcome.none;
      await _tap(tester, 'business-link-none');
      await _tap(tester, 'business-link-confirm');
      expect(asked.sent, ['new', 'none']);
      expect(_outcome(tester), contains(_en.linkedBusinessNothing));
    });
  }

  testWidgets('the opposite direction that waits says who still has to agree', (tester) async {
    await pumpApp(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showBusinessLinkSheet(
            context,
            workspaceId: 'ws-1',
            question: (linkId: 'link-1', business: 'Atelier Plume', record: OppositeRecord.supplier, match: null),
            decide: (_) async => const CommandDone(MirrorOutcome(MirrorState.asked, linkId: 'l', recordId: 'r')),
          ),
          child: const Text('ask'),
        ),
      ),
      overrides: [...standardTestOverrides(), mayManagePurchasesProvider.overrideWithValue(true)],
    );
    await tester.pump();
    await tester.tap(find.text('ask'));
    await _frames(tester);
    await _tap(tester, 'business-link-confirm');
    expect(_outcome(tester), _en.linkedBusinessAskedBack('Atelier Plume'));
  });

  testWidgets('without the right there is no choice; a refused decision is said and can be sent again', (tester) async {
    final asked = _Asked(refusal: const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.notAllowed));
    await _page(tester, asked, mayAdd: false);
    await tapRowAction(tester, 'customer-link', 'confirm', 'link-1');
    await _frames(tester);
    expect(find.text(_en.linkedBusinessOnlySupplier), findsOneWidget);
    expect(_key('business-link-new'), findsNothing);
    await _tap(tester, 'business-link-confirm');
    expect(find.text(_en.businessLinkNotAllowed), findsOneWidget);
    expect(_key('business-link-outcome'), findsNothing, reason: 'nothing was confirmed');
    asked.refusal = null;
    await _tap(tester, 'business-link-confirm');
    expect(asked.sent, ['none']);
    expect(_key('business-link-problem'), findsNothing);
  });

  testWidgets('a buyer becomes a customer; a teacher is confirmed without a question', (tester) async {
    final party = _Party(answer: const MirrorOutcome(MirrorState.made, linkId: 'l', recordId: 'c'));
    await _page(tester, _Asked(), width: 1440, party: party);
    await _tap(tester, 'party-link-confirm-asked-teacher');
    expect(party.sent, ['asked-teacher:none']);
    expect(_key('business-link-sheet'), findsNothing);
    await _tap(tester, 'party-link-confirm-asked-supplier');
    expect(find.text(_en.linkedBusinessAskCustomer('Agence Numa')), findsOneWidget);
    await _tap(tester, 'business-link-confirm');
    expect(party.sent.last, 'asked-supplier:new');
    expect(_outcome(tester), contains(_en.linkedBusinessMadeCustomer('Agence Numa')));
  });

  testWidgets('a customer who left as a member is found by name, with until when they were one', (tester) async {
    final party = _Party(answer: const MirrorOutcome(MirrorState.linked, linkId: 'l', recordId: 'm-anna'));
    final customers = FakeBillingCustomerRepository()
      ..seed(
        'ws-1',
        BillingParty(
          subjectId: 'm-anna',
          revision: 1,
          draft: const BillingPartyDraft(company: 'Anna Design'),
          status: 'exited',
          formerMember: true,
          leftOn: DateTime(2026, 3, 14),
        ),
      );
    await _page(
      tester,
      _Asked(),
      width: 1440,
      party: party,
      more: [billingCustomerRepositoryProvider.overrideWithValue(customers)],
    );
    await _tap(tester, 'party-link-confirm-asked-supplier');
    await _tap(tester, 'business-link-other');
    await tester.enterText(find.descendant(of: _key('business-link-search'), matching: find.byType(EditableText)), 'anna');
    await _frames(tester);
    final row = _key('business-link-record-m-anna');
    expect(find.descendant(of: row, matching: find.text('Was a member until March 2026')), findsOneWidget);
    await _tap(tester, 'business-link-record-m-anna');
    await _tap(tester, 'business-link-confirm');
    expect(party.sent, ['asked-supplier:m-anna']);
  });

  group('the card of a supplier', () {
    late _Suppliers suppliers;
    late _Cards cards;

    /// The card on the supplier as the list has it now.
    Future<void> card(WidgetTester tester, {SupplierRepository? store, List<Override> more = const []}) async {
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: Consumer(
              builder: (context, ref, _) {
                final now = ref.watch(suppliersProvider('ws-1')).value?.first;
                if (now == null) return const SizedBox.shrink();
                return PartyLinkCard(
                  workspaceId: 'ws-1', kind: PartyLinkKind.supplier, subjectId: now.id, subjectName: now.name, supplier: now,
                );
              },
            ),
          ),
        ),
        size: const Size(390, 1200),
        overrides: [
          ...standardTestOverrides(partyLinks: _Party(links: [_confirmed('s-plume')])),
          supplierRepositoryProvider.overrideWithValue(store ?? suppliers),
          businessLinkRepositoryProvider.overrideWithValue(cards),
          ...more,
        ],
      );
      await _frames(tester);
    }

    setUp(() {
      suppliers = _Suppliers();
      cards = _Cards();
    });

    testWidgets('shows only what differs; Use theirs saves it and says what was saved', (tester) async {
      await card(tester);
      expect(find.textContaining('Linked with Atelier Plume since'), findsOneWidget);
      for (final (detail, shown) in [('name', true), ('postalCode', true), ('city', true), ('street', false), ('country', false), ('vatId', false)]) {
        expect(_key('linked-details-line-$detail'), shown ? findsOneWidget : findsNothing, reason: detail);
      }
      expect(find.text(_en.linkedDetailsRegion('ARA')), findsOneWidget);
      expect(suppliers.saved, isEmpty, reason: 'nothing changes by itself');
      await _tap(tester, 'linked-details-use');
      final saved = suppliers.saved.single;
      expect((saved.name, saved.postalCode, saved.city, saved.subdivision), ('Atelier Plume', '34000', 'Montpellier', ''));
      expect((saved.taxId, saved.number), ('FR 11 222', '7'), reason: 'what did not differ stays');
      expect(tester.widget<Text>(_key('linked-details-saved')).data, contains(_en.billingCustomerCity));
      expect(_key('linked-details-differ'), findsNothing);
    });

    testWidgets('a supplier somebody changed meanwhile is not overwritten', (tester) async {
      await card(tester);
      suppliers.all = [const Supplier(id: 's-plume', number: '7', name: 'Plume et fils'), _nord];
      await _tap(tester, 'linked-details-use');
      expect(suppliers.saved, isEmpty);
      expect(find.text(_en.linkedDetailsChanged), findsOneWidget);
      expect(find.text('Plume et fils'), findsOneWidget, reason: 'the comparison is made again');
    });

    testWidgets('what a colleague saves between the check and the takeover is said, and stands until one takes over again', (tester) async {
      final demo = _ColleagueBetween({SupplierColumn.city: 'Paris', SupplierColumn.contact: 'Jo'});
      await card(tester, store: demo);
      await _tap(tester, 'linked-details-use');
      expect((demo.suppliers.first.name, demo.suppliers.first.city), ('Plume SARL', 'Paris'), reason: 'nothing is overwritten');
      final said = tester.widget<Text>(_key('linked-details-problem')).data!;
      expect(said, allOf(contains('Paris'), contains('Lyon'), contains('Ada'), contains(_en.linkedDetailsNotSaved)));
      expect(find.descendant(of: _key('linked-details-line-city'), matching: find.textContaining('Paris')), findsOneWidget,
          reason: 'the comparison is made again');

      await _tap(tester, 'linked-details-use');
      final now = demo.suppliers.first;
      expect((now.name, now.city, now.contact), ('Atelier Plume', 'Montpellier', 'Jo'));
    });

    testWidgets('what a colleague saves of another value in between stands beside the takeover', (tester) async {
      final demo = _ColleagueBetween({SupplierColumn.contact: 'Jo'});
      await card(tester, store: demo);
      await _tap(tester, 'linked-details-use');
      expect(_key('linked-details-saved'), findsOneWidget);
      final now = demo.suppliers.first;
      expect((now.name, now.city, now.contact), ('Atelier Plume', 'Montpellier', 'Jo'));
    });

    testWidgets('details that cannot be read are no "no difference" and can be tried again', (tester) async {
      cards.failing = true;
      await card(tester);
      expect(find.textContaining(_en.linkedDetailsUnread), findsOneWidget);
      expect(_key('linked-details-terms'), findsNothing);
      cards.failing = false;
      await _tap(tester, 'linked-details-retry');
      expect(_key('linked-details-differ'), findsOneWidget);
    });

    testWidgets('while filming, neither the details nor the name of the business show', (tester) async {
      await card(tester, more: [recordingPrivacyProvider.overrideWithValue(true)]);
      expect(_key('party-link-state'), findsOneWidget);
      expect(find.textContaining('Atelier Plume'), findsNothing);
      expect(cards.reads, 0);
    });
  });

  testWidgets('who may only read a customer sees the difference without the button; who manages it saves it', (tester) async {
    final customers = FakeBillingCustomerRepository();
    final id = await customers.create(
      'ws-1',
      const BillingPartyDraft(company: 'Atelier Plume', city: 'Lyon', countryCode: 'FR'),
      requestId: 'r-1',
    );
    Future<void> record({required bool canManage}) async {
      final customer = (await customers.fetch('ws-1')).firstWhere((c) => c.subjectId == id);
      await pumpApp(
        tester,
        Scaffold(
          body: BillingCustomerRecord(
            workspaceId: 'ws-1',
            customer: customer,
            canManage: canManage,
            onEdit: () {},
            link: BillingPartyLink(
              id: 'link-1', subjectId: id, targetWorkspaceId: 'ws-plume', business: 'Atelier Plume',
              state: BillingPartyLinkState.confirmed, requestedAt: _day, decidedAt: _day,
            ),
          ),
        ),
        size: const Size(390, 3000),
        overrides: [
          ...standardTestOverrides(),
          billingCustomerRepositoryProvider.overrideWithValue(customers),
          businessLinkRepositoryProvider.overrideWithValue(_Cards()),
        ],
      );
      await _frames(tester);
    }

    await record(canManage: false);
    expect(_key('linked-details-line-city'), findsOneWidget);
    expect(_key('linked-details-use'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await record(canManage: true);
    await _tap(tester, 'linked-details-use');
    expect(_key('linked-details-saved'), findsOneWidget);
    expect((await customers.fetch('ws-1')).firstWhere((c) => c.subjectId == id).draft.city, 'Montpellier');
  });
}
