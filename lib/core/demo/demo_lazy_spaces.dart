// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3846 — the Demo builds a space when it is first read, not all at the start.
// What does it: the spaces beside the main one, the stores each keeps for the
// session, and the seeding that makes a space's data the same whenever it is
// built. The fixture delegates to one of these (`DemoFixture.london` ...).
import 'data/demo_class_week.dart' show demoClassesAt;
import 'data/demo_feature_gate.dart';
import 'data/demo_workspace_domain.dart' show WorkspacePermission, effectivePermissions;
import 'data/money/demo_document_numbering.dart' show demoBeforeSeries;
import 'data/money/demo_issuing.dart';
import 'demo_at_once.dart';
import 'demo_dataset.dart';
import 'demo_fixture.dart';
import 'demo_freelancer_space.dart';
import 'demo_house_space.dart';
import 'demo_london_space.dart';
import 'demo_new_york_space.dart';
import 'demo_persona.dart';
import 'demo_pilates_space.dart';
import 'demo_practice_space.dart';
import 'demo_second_space.dart';
import 'demo_shop_space.dart';
import 'demo_space_finish.dart';
import 'demo_space_goods_abroad.dart' show demoGoodsAbroadReads;
import 'demo_space_listing.dart';
import 'demo_space_orders.dart' show demoCustomerOrders;
import 'demo_space_rentals.dart' show demoRentalChargesMade;
import 'demo_space_stores.dart';
import 'demo_spaces.dart';
import 'demo_studio_space.dart';
import 'demo_trade_city_space.dart';
import 'demo_twin_space.dart';
import 'seed/demo_billing_customer_seed.dart' show demoBillingCustomerIds;
import 'seed/demo_member_numbers_seed.dart';
import 'seed/demo_trade_city_seed.dart';

/// #3846 — the listings of the spaces beside the main one.
typedef DemoListings = ({
  DemoSpaceListing leipzig,
  DemoSpaceListing london,
  DemoSpaceListing newYork,
  DemoSpaceListing zurich,
  DemoSpaceListing milan,
  DemoSpaceListing practice,
  DemoSpaceListing house,
  DemoSpaceListing freelancer,
  DemoSpaceListing shop,
  DemoSpaceListing studio,
  DemoSpaceListing pilates,
});

class DemoLazySpaces {
  DemoLazySpaces(this._home, this.listings, this._twinSource);

  final DemoFixture _home;
  final DemoListings listings;
  final DemoTwinSource _twinSource;

  final Set<DemoSpaceKey> built = {DemoSpaceKey.home};
  int _seeding = 0;

  /// The persona the session looks through now (set by the fixture).
  DemoPersona persona = initialDemoPersona;

  /// #3846 — the spaces beside this one are built when first read, each on
  /// its own, seeded as it is whenever that is (see [seeded]).
  ///
  /// The second space (Leipzig), with repositories of its own.
  late final DemoSecondSpaceData secondSpace = _space(
    DemoSpaceKey.leipzig,
    listings.leipzig,
    () => DemoSecondSpaceData.build(
      listing: listings.leipzig,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );
  late final DemoLondonData london = _space(
    DemoSpaceKey.london,
    listings.london,
    () => DemoLondonData.build(
      listing: listings.london,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );
  late final DemoNewYorkData newYork = _space(
    DemoSpaceKey.newYork,
    listings.newYork,
    () => DemoNewYorkData.build(
      listing: listings.newYork,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #3832 — the trade cities: Zurich (francs) and Milan (euros).
  late final DemoTradeCityData zurich = _space(
    DemoSpaceKey.zurich,
    listings.zurich,
    () => DemoTradeCityData.build(
      city: demoZurich,
      listing: listings.zurich,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );
  late final DemoTradeCityData milan = _space(
    DemoSpaceKey.milan,
    listings.milan,
    () => DemoTradeCityData.build(
      city: demoMilan,
      listing: listings.milan,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #3863 — the practice in Berlin: the one business without places.
  late final DemoPracticeData practice = _space(
    DemoSpaceKey.practice,
    listings.practice,
    () => DemoPracticeData.build(
      listing: listings.practice,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #4168 — Kessler Conseil: a freelancer's business, owned by Bruno.
  late final DemoFreelancerData freelancer = _space(
    DemoSpaceKey.freelancer,
    listings.freelancer,
    () => DemoFreelancerData.build(
      listing: listings.freelancer,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #4365 — the Épicerie du Marché: a shop, owned by Bruno.
  late final DemoShopData shop = _space(
    DemoSpaceKey.shop,
    listings.shop,
    () => DemoShopData.build(
      listing: listings.shop,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #3631 — Studio Brighton: a studio, owned by Ada.
  late final DemoStudioData studio = _space(
    DemoSpaceKey.studio,
    listings.studio,
    () => DemoStudioData.build(
      listing: listings.studio,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// Emil Brandt Pilates: the business of a practitioner who hires the studio's rooms.
  late final DemoPilatesData pilates = _space(
    DemoSpaceKey.pilates,
    listings.pilates,
    () => DemoPilatesData.build(
      listing: listings.pilates,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #4005 — the house abroad the Demo adds: empty, dormant until added.
  late final DemoHouseData house = _space(
    DemoSpaceKey.house,
    listings.house,
    () => DemoHouseData.build(
      listing: listings.house,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #3302 — the main space's development twin, with stores of its own.
  late final DemoTwinData twin = _space(
    DemoSpaceKey.twin,
    _twinSource.listing,
    () => DemoTwinData.build(
      source: _twinSource,
      actor: () => activeMemberId,
      now: _home.seededAt,
    ),
  );

  /// #3865 — what each space keeps for the whole session (purchases,
  /// suppliers, bank, books, lease, register, rooms, guest passes, cost
  /// rules): built when first read, once per space, so a switch of persona
  /// reaches the same stores and a Reset (a new fixture) the seeded ones.
  late final DemoSpaces<DemoSpaceStores> stores = DemoSpaces((key) {
    space(key); // whole before anything it keeps is read
    return _kept.at(key);
  });
  late final DemoSpaces<DemoSpaceStores> _kept = DemoSpaces(
    (key) => seeded(key, () => buildDemoSpaceStores(_home, key)),
  );

  /// The space [key] names, built now if it was not yet, and whole: what its business did before the visitor came is
  /// done when it is handed out, so its first reader finds the figures every later one finds.
  DemoSpaceParts space(DemoSpaceKey key) {
    final space = _wired(key);
    if (_finished.add(key)) seeded(key, () => demoAtOnce(() => finishDemoSpace(_home, key)));
    return space;
  }

  final Set<DemoSpaceKey> _finished = {};

  DemoSpaceParts _wired(DemoSpaceKey key) => _issuing(key, switch (key) {
    DemoSpaceKey.home => _home,
    DemoSpaceKey.leipzig => secondSpace,
    DemoSpaceKey.london => london,
    DemoSpaceKey.newYork => newYork,
    DemoSpaceKey.zurich => zurich,
    DemoSpaceKey.milan => milan,
    DemoSpaceKey.practice => practice,
    DemoSpaceKey.house => house,
    DemoSpaceKey.freelancer => freelancer,
    DemoSpaceKey.shop => shop,
    DemoSpaceKey.studio => studio,
    DemoSpaceKey.pilates => pilates,
    DemoSpaceKey.twin => twin,
  });

  /// #4566 -- the space's invoice commands read its business as it stands when
  /// a document is issued: the language the document is frozen in comes from it.
  DemoSpaceParts _issuing(DemoSpaceKey key, DemoSpaceParts space) {
    // #4996 -- the space's quotes and orders are seeded before its series are first shown or drawn from
    if (!_realizing.contains(key)) {
      _realizing.add(key);
      demoBeforeSeries[space.money] = () {
        stores.at(key).customerQuotes;
        demoCustomerOrders(_home, key);
      };
    }
    // its classes are on its own clock and step over its closed days
    demoClassesAt(space.money, key.id,
        zoneName: () => _home.workspaces.workspaces.where((w) => w.id == key.id).firstOrNull?.timezone,
        closedDays: () => space.workspaces.closureDays.map((c) => c.day));
    // a draft bills the space's own rentals
    space.money.standaloneInvoiceCommands.rentals ??= () => demoRentalChargesMade(_home, key);
    // and asks about its goods from the space's own customers and people
    demoGoodsAbroadReads(_home, key, space.money.standaloneInvoiceCommands.abroad);
    // an invoice to a customer who is no member names them as the business's list of customers does
    space.money.invoiceQueries.buyers.customer ??=
        demoCustomerBuyer(() => stores.at(key).billingCustomers.of(key.id));
    _keepLeasedFloors(key, space);
    return _issuingBusiness(space);
  }

  /// A floor of [space] stays at its site while two running leases would cover it at another one.
  void _keepLeasedFloors(DemoSpaceKey key, DemoSpaceParts space) {
    space.floorPlan.floorsMoved ??= () {
      final me = space.workspaces.myMember, business = space.workspaces.target(key.id);
      final rights = business == null ? const <WorkspacePermission>{} : effectivePermissions(me, business);
      stores.at(key).figures.contracts.lease.checkFloors(
        reads: rights.contains(WorkspacePermission.viewFinances) || rights.contains(WorkspacePermission.manageLease),
      );
    };
    space.floorPlan
      ..siteToday = (() => stores.at(key).periods.today)
      ..siteOpenFrom = () {
        final closed = [for (final p in stores.at(key).periods.periods) if (p.closed) p.to]..sort();
        return closed.isEmpty ? null : DateTime(closed.last.year, closed.last.month, closed.last.day + 1);
      }
      ..siteName = (id) =>
          space.workspaces.sites.where((s) => id == null ? s.isDefault : s.id == id).firstOrNull?.name ?? '';
    space.workspaces.leaveSite ??= (siteId) => space.floorPlan.moveFloors([
      for (final level in space.floorPlan.levels)
        if (level.siteId == siteId) level.id,
    ], null);
  }

  final Set<DemoSpaceKey> _realizing = {};

  /// [space] with the business its commands read: what they issue in its name, and which functions it has switched on.
  DemoSpaceParts _issuingBusiness(DemoSpaceParts space) => space
    ..floorPlan.requireFunction ??= demoFunctionsGate(space.workspaces)
    ..reservations.refusalOf ??= ((feature) => demoFeatureRefusal(space.workspaces, feature))
    ..events.requireFunction ??= demoFunctionsGate(space.workspaces)
    ..money.functions ??= DemoMoneyFunctions(space.workspaces)
    ..money.standaloneInvoiceCommands.business ??= space.workspaces
    // #4718 -- the space's catalogue reads its carnets and its people
    ..money.useCatalogue.credits ??= space.credits
    ..money.useCatalogue.business ??= space.workspaces
    // #5248 -- a deal's price follows the space's Price negotiations switch
    ..money.accountCommands.business ??= space.workspaces;

  /// #3846 — the spaces built so far: the main space, and each other space
  /// from its first read.
  Set<DemoSpaceKey> get builtSpaces => {...built};

  /// Every space's coherence problems (builds the spaces not yet built; a
  /// space is checked as it is built, and refused if it is not coherent).
  /// #4005 — the house abroad is checked once it is added: dormant, it is
  /// in no list and holds nothing. #3631 — so are the studio and its tenant's business, until their link opens them.
  List<String> validateAllSpaces() => [
    for (final key in DemoSpaceKey.values)
      if (!(key == DemoSpaceKey.house && listings.house.dormant) &&
          !(key == DemoSpaceKey.studio && listings.studio.dormant) &&
          !(key == DemoSpaceKey.pilates && listings.pilates.dormant))
        ...validateDemoFixture(
          workspaces: space(key).workspaces,
          plan: space(key).floorPlan,
          reservations: space(key).reservations,
          money: space(key).money,
          customerIds: key == DemoSpaceKey.home ? demoBillingCustomerIds : const {},
        ),
  ];

  /// Who the session is currently acting as (#1565); while a space is being
  /// seeded, the persona the session started as.
  String get activeMemberId =>
      _seeding > 0 ? initialDemoPersona.memberId : _home.actor.memberId;

  T _space<T extends DemoSpaceParts>(
    DemoSpaceKey key,
    DemoSpaceListing listing,
    T Function() build,
  ) {
    final made = seeded(key, () {
      final space = build();
      wireDemoParties(space.money, space.workspaces); // #4833 its own name, address, people
      numberDemoMembers(space.workspaces, space.money); // #4859 its members' numbers, from its own series
      // Fails closed, and says what is wrong (#1373): a space that points at a
      // member or a seat that does not exist looks fine until a screen opens it.
      final problems = validateDemoFixture(
        workspaces: space.workspaces,
        plan: space.floorPlan,
        reservations: space.reservations,
        money: space.money,
      );
      if (problems.isNotEmpty) {
        throw StateError(
          'the demo session is not coherent: ${problems.join('; ')}',
        );
      }
      // Once a persona has been taken, every roles store knows its caller.
      if (persona != initialDemoPersona) {
        space.roles.callerMemberId = _home.actor.memberId;
      }
      return space;
    });
    built.add(key);
    return made;
  }

  /// #3846 — runs [build], which seeds the space [key] (or its stores), as the
  /// session started: acting as the persona it began with, over the cast as
  /// seeded. A space's data is therefore the same whether it is built first or
  /// last, and whichever persona is being looked through when it is.
  T seeded<T>(DemoSpaceKey key, T Function() build) {
    final outermost = _seeding == 0;
    final swap = outermost && persona != initialDemoPersona;
    if (swap) viewDemoPeopleAs(_home.workspaces, initialDemoPersona.person);
    _seeding++;
    try {
      final listing = switch (key) {
        DemoSpaceKey.home => null,
        DemoSpaceKey.leipzig => listings.leipzig,
        DemoSpaceKey.london => listings.london,
        DemoSpaceKey.newYork => listings.newYork,
        DemoSpaceKey.zurich => listings.zurich,
        DemoSpaceKey.milan => listings.milan,
        DemoSpaceKey.practice => listings.practice,
        DemoSpaceKey.house => listings.house,
        DemoSpaceKey.freelancer => listings.freelancer,
        DemoSpaceKey.shop => listings.shop,
        DemoSpaceKey.studio => listings.studio,
        DemoSpaceKey.pilates => listings.pilates,
        DemoSpaceKey.twin => _twinSource.listing,
      };
      return listing == null
          ? build()
          : listing.seeded(_home.actor.memberId, build);
    } finally {
      _seeding--;
      if (swap) viewDemoPeopleAs(_home.workspaces, persona.person);
    }
  }

  /// Every listing of a space beside the main one.
  List<DemoSpaceListing> get everyListing => [
    listings.leipzig,
    listings.london,
    listings.newYork,
    listings.zurich,
    listings.milan,
    listings.practice,
    listings.house,
    listings.freelancer,
    listings.shop,
    listings.studio,
    listings.pilates,
    _twinSource.listing,
  ];
}
