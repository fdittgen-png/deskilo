// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3863 — the Demo's practice: a consulting practice in Berlin, the one Demo
// business without places (the reference business, Atelier du Marché, cannot
// hold that variant). Its features are those of a space created today with
// the practice's kind applied on top, as the kind sheet applies it: no place
// booking, no floor plan, no seat. Its people are the cast's first three and
// a few clients; its money is three years of monthly invoices for its own
// services, in euros with German VAT.
// #4833 -- its legal identity is complete (VAT number, trade register, the
// German rates in force, VAT management on): what its own page asks for is
// what its invoices carry. No tariff band charges a subscription and its
// owner holds no half-day allowance; last month's one invoice to issue is a
// new client's.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../../../features/workspace/domain/business_kind_proposal.dart';
import '../../../features/workspace/domain/member.dart';
import '../../../features/workspace/domain/workspace.dart';
import '../../../features/workspace/domain/workspace_feature.dart';
import '../../../features/workspace/domain/workspace_permission.dart';
import '../data/business_kind_repository.dart';
import '../data/demo_money.dart';
import '../data/workspace_repository.dart';
import '../demo_dataset.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import 'demo_city_money_seed.dart';
import 'demo_city_people_seed.dart';
import 'demo_money_seed.dart' show demoFrenchVatRates;

const demoPracticeName = 'Lindner Beratung';

/// The practice's country: Leipzig's, reused (#3863).
const demoPracticeCountry = 'DE';

/// #4833 -- the practice's entry in the trade register: its company
/// identifier and the register line its documents print.
@visibleForTesting
const demoPracticeTradeRegister = 'HRB 228410';

/// #4833 -- the German rates the practice charges, the standard one its
/// default: every invoice it issues is taxed at the default rate in force.
/// Each is named as the Demo names that kind of rate: one label per kind.
final demoPracticeVatRates = [
  _rateOfKind('demo-vat-20', id: 'practice-vat-19', percent: 19),
  _rateOfKind('demo-vat-55', id: 'practice-vat-7', percent: 7),
];

/// A rate of [percent] of the same kind (label, group, default) as the Demo's French rate [kindId].
VatRate _rateOfKind(String kindId, {required String id, required double percent}) {
  final kind = demoFrenchVatRates.firstWhere((r) => r.id == kindId);
  return VatRate(id: id, label: kind.label, percent: percent, isDefault: kind.isDefault, groupKey: kind.groupKey);
}

/// The client who came to the practice last month: who builds the practice names them to its money.
const demoPracticeNewClient = 'practice-member-5';

/// The name of the practice's client [memberId]; null for anybody else.
String? demoPracticeClientName(String memberId) {
  final number = int.tryParse(memberId.replaceFirst('practice-member-', ''));
  return number == null || number < 1 || number > _clients ? null : demoCityPersonName(39 + number);
}

/// The practice's clients by member id with their names, the new one last.
final demoPracticeClients = [
  for (var number = 1; number <= _clients; number++)
    (id: 'practice-member-$number', name: demoCityPersonName(39 + number)),
  (id: demoPracticeNewClient, name: demoCityPersonName(40 + _clients)),
];

/// The practice's features: a new space's, the kind's profile applied on top
/// (with the parents it needs), and the Overview it opens on.
Map<String, bool> _practiceFlags() {
  final fresh = defaultFeatureFlagsForNewWorkspace();
  return {
    ...fresh,
    ...proposalFor(
      profile: demoKindProfile('practice'),
      raw: resolveEnabledFeatures(fresh),
      country: demoPracticeCountry,
    ).flags,
    WorkspaceFeature.workspaceOverview.dbKey: true,
    WorkspaceFeature.clientRecords.dbKey: true,
    // the inbox where the practice answers what its linked supplier sends
    WorkspaceFeature.einvoiceCustomerDelivery.dbKey: true,
  };
}

/// What each role may do in the practice: the everyday rights, and for its practitioner, who is an administrator here,
/// the client records too. Who read them, and their export, stay with the owner.
Map<String, Object?> _practiceRights() {
  final Map<String, Object?> everyday = everydayMatrix();
  final adviser = PermissionRole.admin.name;
  return {
    ...everyday,
    adviser: [
      ...?everyday[adviser] as List<Object?>?,
      WorkspacePermission.readClientRecords.wireName,
      WorkspacePermission.writeClientRecords.wireName,
      WorkspacePermission.recordClientConsent.wireName,
    ],
  };
}

/// The practice as its owner set it up: German, in euros, registered for VAT.
Workspace demoPracticeSpace() => Workspace(
  id: demoPracticeSpaceId,
  rolePermissions: _practiceRights(),
  name: demoPracticeName,
  countryCode: demoPracticeCountry,
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  inviteCode: 'LINDNER2026',
  featureFlags: _practiceFlags(),
  environment: 'prod',
  address: 'Kastanienallee 12, 10435 Berlin',
  street: 'Kastanienallee 12',
  postalCode: '10435',
  city: 'Berlin',
  vatRegime: 'vat_registered',
  vatId: 'DE294718365',
  legalId: demoPracticeTradeRegister,
  // the account number the German banks print as their example
  paymentInstructions: const {'iban': 'DE89 3704 0044 0532 0130 00'},
  invoiceLegal: const {'registration': demoPracticeTradeRegister},
  branding: const {
    'seed_color': '#0F766E',
    'pattern': 'dots',
    'symbol_text': 'LB',
    'symbol_color': '#0F766E',
  },
);

/// The practice's clients, people of the city.
const _clients = 4;

/// Ada owns the practice and Chiara advises there; four city clients and Bruno receive its invoices.
/// Bruno also belongs to the coworking organisation. A persona switch moves
/// the "mine" pointer; the city clients keep their original invoice order.
void seedPracticePeople(FakeWorkspaceRepository space) {
  final owner = demoCast.first;
  space
    ..myMember = Member(
      id: owner.memberId,
      workspaceId: demoPracticeSpaceId,
      userId: owner.userId,
      isAdmin: true,
      isOwner: true,
      status: MemberStatus.active,
      // #4833 -- a business without places: no subscription, no half-day
      subscriptionPct: 0,
    )
    ..memberNames[owner.memberId] = owner.name
    ..memberEmails[owner.memberId] = owner.email;
  for (var i = 0; i < _clients; i++) {
    final id = 'practice-member-${i + 1}';
    space.otherMembers.add(
      Member(
        id: id,
        workspaceId: demoPracticeSpaceId,
        userId: 'practice-user-${i + 1}',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
        subscriptionPct: 0,
      ),
    );
    space.memberNames[id] = demoPracticeClientName(id)!;
    space.memberEmails[id] = 'practice.client${i + 1}@example.test';
  }
  final customer = DemoPersona.member.person;
  space.otherMembers.add(Member(
    id: customer.memberId,
    workspaceId: demoPracticeSpaceId,
    userId: customer.userId,
    isAdmin: false,
    isOwner: false,
    status: MemberStatus.active,
    subscriptionPct: 0,
  ));
  space.memberNames[customer.memberId] = customer.name;
  space.memberEmails[customer.memberId] = customer.email;
  // the practitioner: the one person of the practice who advises beside the owner
  final practitioner = DemoPersona.admin.person;
  space.otherMembers.add(Member(
    id: practitioner.memberId,
    workspaceId: demoPracticeSpaceId,
    userId: practitioner.userId,
    isAdmin: true,
    isOwner: false,
    status: MemberStatus.active,
    subscriptionPct: 0,
  ));
  space.memberNames[practitioner.memberId] = practitioner.name;
  space.memberEmails[practitioner.memberId] = practitioner.email;
}

/// Publish the two timed consultations from the practice's existing catalogue.
/// Their names, prices and tax treatment stay those of its own invoices.
void seedPracticePublicServices(DemoMoney money) {
  const shown = {'practice-service-0', 'practice-service-4'};
  money.services.setAll(0, [
    for (final service in money.services)
      if (shown.contains(service.id)) service.copyWith(isPublic: true) else service,
  ]);
}

/// What the practice invoices: a monthly advisory retainer and its own
/// services, never a place.
const CityMoneyWords demoPracticeMoneyWords = (
  title: 'Beratung',
  fee: 'Monthly advisory retainer',
  memberAddress: 'Musterstraße, Berlin',
  billsOwner: false,
  catalogue: [
    ('Consultation hour', 9000, false),
    ('Workshop, half a day', 45000, false),
    ('Written opinion', 30000, false),
    ('Document review', 6000, false),
    ('Phone advice (15 min)', 2500, false),
    ('Copies and binding', 20, false),
    ('Follow-up meeting', 7000, false),
    ('Travel to the client', 4000, false),
    ('Express handling', 5000, false),
  ],
);

/// #4833 -- the practice's money as a business without places keeps it: no
/// subscription tariff, and the German rates in force.
void seedPracticeTaxes(DemoMoney money) {
  money
    ..feeBands.clear()
    ..vatRates = List.of(demoPracticeVatRates);
}

/// The client who came last month for the first time, listed with the practice's other people: a page that reads the
/// people before the practice's money is made must not miss them.
void seedPracticeNewClientPerson(FakeWorkspaceRepository space, DateTime now) {
  space.otherMembers.add(Member(
    id: demoPracticeNewClient,
    workspaceId: demoPracticeSpaceId,
    userId: 'practice-user-${_clients + 1}',
    isAdmin: false,
    isOwner: false,
    status: MemberStatus.active,
    subscriptionPct: 0,
    joinedAt: DateTime(now.year, now.month - 1),
  ));
  space.memberNames[demoPracticeNewClient] = demoCityPersonName(40 + _clients);
  space.memberEmails[demoPracticeNewClient] =
      'practice.client${_clients + 1}@example.test';
}

/// #4833 -- what the client who came last month owes: their consultations of
/// that month, each a service of the practice's catalogue at its price, wait to
/// be invoiced (the month's one invoice to issue, after the seeded ones).
void seedPracticeNewClient(DemoMoney money, DateTime now) {
  final month = DateTime(now.year, now.month - 1);
  final period = yearMonth(month.year, month.month);
  const sessions = [('practice-service-1', 8), ('practice-service-0', 22)];
  for (final (i, (serviceId, day)) in sessions.indexed) {
    final service = money.services.firstWhere((s) => s.id == serviceId);
    money.ledger.add(LedgerEntry(
      id: 'practice-new-client-$i',
      memberId: demoPracticeNewClient,
      kind: LedgerKind.charge,
      category: LedgerCategory.service,
      amountCents: service.priceCents,
      description: service.name,
      period: period,
      createdAt: DateTime(month.year, month.month, day, 10),
    ));
  }
}
