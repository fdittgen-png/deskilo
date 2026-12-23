// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Emil Brandt Pilates, the Demo's practitioner who hires a room: the other side of Studio Brighton's room hire. Emil owns
// it, Bruno keeps its books, and ten clients with no account bought a place in the class he gave in the hired Studio A.
//
// The figures are fixed so the journey can reconcile them: ten places at GBP 25.00 = GBP 250.00, still to be paid, and one
// bill of GBP 60.00 from the studio, entered by hand and unpaid.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../../time/calendar_days.dart';
import '../data/business_kind_repository.dart';
import '../data/demo_money.dart';
import '../data/purchase_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_dataset.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import 'demo_business_shell.dart';
import 'demo_session_seed.dart' show demoStudioHireInvoiceNumber, demoStudioHiredRooms, demoStudioZone;
import 'purchasing/demo_purchasing_domain.dart';

const _name = 'Emil Brandt Pilates';
const _address = (street: '7 Church Road', postalCode: 'BN3 2FL', city: 'Hove');

/// The place in the class, as its ten invoices name it, and its price.
const _class = 'Morning class';
const _placeCents = 2500;

/// What the studio charged for Studio A.
const _hireCents = 6000;

/// Emil as the owner of his own business: apart from the member he is in the studio.
const _emil = DemoPerson(
  memberId: 'pilates-owner-emil',
  userId: 'user-pilates-emil',
  name: 'Emil Brandt',
  email: 'emil@pilates.example',
  subscriptionPct: 0,
);

/// The clients of the class, none of them with an account.
const _clients = [
  ('pilates-client-1', 'Hannah Price'),
  ('pilates-client-2', 'Oliver Grant'),
  ('pilates-client-3', 'Priya Nair'),
  ('pilates-client-4', 'Tom Whitaker'),
  ('pilates-client-5', 'Grace Lowe'),
  ('pilates-client-6', 'Samuel Reid'),
  ('pilates-client-7', 'Molly Fraser'),
  ('pilates-client-8', 'Jack Doyle'),
  ('pilates-client-9', 'Amira Khan'),
  ('pilates-client-10', 'Lucy Barnes'),
];

/// The business as Emil set it up: British, in pounds, on the studio's clock, of the kind `freelancer`.
DemoBusinessRow demoPilatesSpace() => demoBusinessRow((
  id: demoPilatesSpaceId,
  name: _name,
  country: 'GB',
  currency: 'GBP',
  timezone: demoStudioZone,
  invite: 'PILATES2026',
  address: _address,
  branding: const {
    'seed_color': '#0F766E',
    'pattern': 'dots',
    'symbol_text': 'EB',
    'symbol_color': '#0F766E',
  },
  registered: null,
), demoKindProfile('freelancer'));

/// Emil owns the business and Bruno keeps its books as an administrator: the visitor looks at it as Bruno, who is nobody in
/// the studio, as Ada is nobody here.
void seedPilatesPeople(FakeWorkspaceRepository space) {
  final keeper = DemoPersona.member.person;
  seedDemoBusinessPeople(space, demoPilatesSpaceId, _emil, [(keeper.memberId, keeper.name), ..._clients]);
  final at = space.otherMembers.indexWhere((m) => m.id == keeper.memberId);
  space
    ..otherMembers[at] = space.otherMembers[at].copyWith(userId: keeper.userId, isAdmin: true)
    ..memberEmails[keeper.memberId] = keeper.email;
}

/// Ten places sold in one class, an invoice each, not paid yet: the class Emil gave when Studio A was last his.
void seedPilatesSales(DemoMoney money, DateTime today) {
  final day = demoStudioHiredRooms(today).last.details.startsAt;
  for (final (i, (id, name)) in _clients.indexed) {
    money.invoices.add(Invoice(
      id: 'pilates-sale-${i + 1}',
      workspaceId: demoPilatesSpaceId,
      memberId: id,
      number: 'EB-2026-${'${i + 1}'.padLeft(4, '0')}',
      issuedAt: day,
      title: _class,
      lines: const [InvoiceLine(label: _class, amountCents: _placeCents)],
      totalCents: _placeCents,
      currency: 'GBP',
      memberName: name,
      memberAddress: '',
      workspaceName: _name,
      workspaceAddress: '${_address.street}, ${_address.postalCode} ${_address.city}',
      issuerName: _emil.name,
      signature: 'b' * 64,
      keepsOriginal: true,
    ));
  }
}

/// What the business owes: the hire of Studio A, entered by hand from the studio's invoice. The two businesses share no
/// record, only the number printed on the paper.
void seedPilatesPurchases(FakePurchaseRepository purchases, DateTime today) => purchases.addApprovedBill(
  PurchaseDetail(
    summary: PurchaseSummary(
      id: 'pilates-bill-room',
      kind: PurchaseKind.bill,
      state: PurchaseState.draft,
      category: 'Rent',
      reference: demoStudioHireInvoiceNumber,
      currency: 'GBP',
      grossCents: _hireCents,
      receivedOn: DateTime(today.year, today.month),
    ),
    revision: 1,
    lines: const [
      PurchaseLine(lineNo: 1, description: 'Studio A, two hours', grossCents: _hireCents, recognitionKind: 'operating'),
    ],
    sources: const [],
    supplierName: 'Studio Brighton',
    dueOn: addCalendarDays(today, 14),
  ),
  'pilates-supplier-studio',
);
