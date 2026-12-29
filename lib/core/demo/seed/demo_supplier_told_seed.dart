// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's businesses tell their suppliers: the practice tells Kessler Conseil, since the day the two were linked,
// that an invoice was refused and whether it was opened. One set for the visit, whichever side is open.
import '../data/fake_supplier_told.dart';
import '../demo_fixture.dart';
import '../demo_space_ids.dart';
import '../demo_spaces.dart';
import 'demo_freelancer_seed.dart';
import 'demo_party_link_seed.dart';

final _told = Expando<FakeSupplierTold>('what suppliers are told');

/// What suppliers are told in the Demo; [workspaceId] says which business is open and [now] the time, for whoever answers an
/// inbox. The list of links says from then on what was set here.
FakeSupplierTold demoSupplierTold(
  DemoFixture fixture, {
  String? Function()? workspaceId,
  DateTime Function()? now,
}) {
  final told = demoSupplierToldBook(fixture);
  if (workspaceId != null) told.open = workspaceId;
  if (now != null) told.now = now;
  demoPartyLinks(fixture, fixture.stores.at(DemoSpaceKey.home).buying.suppliers).toldOf = told.settingOf;
  return told;
}

/// The same set for the seed of an inbox, which is made while the stores are: it reads none of them yet.
FakeSupplierTold demoSupplierToldBook(DemoFixture fixture) => _told[fixture] ??= _seed(fixture, FakeSupplierTold(
  holds: (workspaceId, right) => demoHoldsRight(fixture, workspaceId, right),
  recordsPurchases: (workspaceId) => demoRecordsPurchases(fixture, workspaceId),
  linkState: (workspaceId, linkId) => demoPartyLinks(
    fixture,
    fixture.stores.at(DemoSpaceKey.home).buying.suppliers,
  ).supplierLink(workspaceId, linkId)?.state,
  customerLinked: (seller, buyer) => demoBillingPartyLinks(fixture).holdsAsCustomer(seller, buyer),
  inboxOf: (workspaceId) => fixture.stores.at(DemoSpaceKey.of(workspaceId)).buying.inbox,
  now: () => fixture.seededAt,
));

/// The practice's link with Kessler Conseil, by which its invoices came.
final _kesslerLinkId = 'party-link-seed-${demoPracticeKesslerSupplier().id}';

/// What stood before the visitor came: the practice tells Kessler Conseil since their link was confirmed, and it has refused
/// one invoice since.
FakeSupplierTold _seed(DemoFixture fixture, FakeSupplierTold told) {
  DateTime daysAgo(int days) => fixture.seededAt.subtract(Duration(days: days));
  told.seedTold(_kesslerLinkId, daysAgo(demoLindnerAskedDaysAgo - demoLindnerAnsweredAfterDays));
  for (final id in const [demoLindnerInvoiceId, demoLindnerRefusedInvoiceId]) {
    told.arrived('demo-linked-$id', (
      seller: demoFreelancerSpaceId,
      buyer: demoPracticeSpaceId,
      invoiceId: id,
      linkId: _kesslerLinkId,
    ));
  }
  return told..seedRefused(demoLindnerRefusedInvoiceId, daysAgo(demoLindnerRefusedDaysAgo), demoLindnerRefusedReason);
}
