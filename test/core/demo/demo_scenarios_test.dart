// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The demo's checklist: every feature of the registry, in every process
// of the catalogue, has a scenario a visitor can perform or watch — the
// state that makes it demonstrable, and the persona who acts on it.
//
// A feature added to the registry fails the first test until it is given a
// scenario here (and the data that makes it true in the seeds), or is
// listed in `demoFeaturesLeftOff` with the reason it cannot work without a
// live server. Three kinds of scenario:
//   * a STATE the seeds hold (a bill waiting for approval, a lease
//     difference to accept), checked against the fixture;
//   * an ACTION the persona starts from the seeded data (book for someone
//     else, block a seat), checked for its precondition;
//   * a SWITCH that changes how the app behaves everywhere (animations,
//     regional formats), demonstrated by being on.
import 'dart:async';

import 'package:deskilo/app/desk_members/demo_employment.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/data/asset_valuation_repository.dart';
import 'package:deskilo/core/demo/data/bank_statement_demo_seed.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/demo_availability.dart';
import 'package:deskilo/core/demo/data/demo_item_compositions.dart';
import 'package:deskilo/core/demo/data/demo_item_groups.dart';
import 'package:deskilo/core/demo/data/demo_kiosk_devices.dart';
import 'package:deskilo/core/demo/data/demo_me_calendar.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/demo_promotions.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart' show DemoSessionJoinRequests, demoRoomHire, demoRoomReservations;
import 'package:deskilo/core/demo/data/demo_stock_code_resolver.dart';
import 'package:deskilo/core/demo/data/demo_stock_config_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_cycle_counts.dart';
import 'package:deskilo/core/demo/data/demo_stock_expiry.dart';
import 'package:deskilo/core/demo/data/demo_stock_handling_units.dart';
import 'package:deskilo/core/demo/data/demo_stock_ledger.dart';
import 'package:deskilo/core/demo/data/demo_stock_operations.dart';
import 'package:deskilo/core/demo/data/demo_stock_queries.dart';
import 'package:deskilo/core/demo/data/demo_stock_receiving_commands.dart';
import 'package:deskilo/core/demo/data/demo_stock_registry.dart';
import 'package:deskilo/core/demo/data/demo_stock_reorder.dart';
import 'package:deskilo/core/demo/data/demo_stock_reversals.dart';
import 'package:deskilo/core/demo/data/demo_stock_tags.dart';
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_till_lots.dart' show DemoTillStock;
import 'package:deskilo/core/demo/data/demo_tse_connection.dart';
import 'package:deskilo/core/demo/data/demo_tse_counter.dart';
import 'package:deskilo/core/demo/data/demo_tse_signer.dart';
import 'package:deskilo/core/demo/data/demo_workspace_units.dart';
import 'package:deskilo/core/demo/data/fake_counterparts.dart' show CounterpartKind;
import 'package:deskilo/core/demo/data/fake_organisation_repository.dart';
import 'package:deskilo/core/demo/data/fixture_clock.dart';
import 'package:deskilo/core/demo/data/kpi_repositories.dart';
import 'package:deskilo/core/demo/data/lease_commitment_repository.dart';
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/room_rental_repository.dart';
import 'package:deskilo/core/demo/data/workspace_asset_repository.dart';
import 'package:deskilo/core/demo/demo_businesses_summary.dart';
import 'package:deskilo/core/demo/demo_clock.dart' show demoAt, demoDateOf;
import 'package:deskilo/core/demo/demo_dataset.dart' show demoKioskDevice;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_london_space.dart';
import 'package:deskilo/core/demo/demo_new_york_space.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_fulfilments.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_space_orders.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_space_stores.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_asset_seed.dart';
import 'package:deskilo/core/demo/seed/demo_book_period_seed.dart';
import 'package:deskilo/core/demo/seed/demo_counterpart_seed.dart';
import 'package:deskilo/core/demo/seed/demo_flags.dart';
import 'package:deskilo/core/demo/seed/demo_lease_seed.dart';
import 'package:deskilo/core/demo/seed/demo_organisation_seed.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_order_seed.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/core/demo/seed/demo_remote_link_seed.dart';
import 'package:deskilo/core/demo/seed/demo_room_seed.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoStudioDaliaMemberId;
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show DemoAppointments, demoHireRules, demoPractitionerEngagements, demoSessionProducts, demoStudioHire, demoStudioZone, demoTreatmentRoomId;
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/demo/seed/demo_valuation_seed.dart';
import 'package:deskilo/features/directory/application/availability_search.dart';
import 'package:deskilo/features/directory/domain/availability_answer.dart';
import 'package:deskilo/features/directory/domain/availability_outcome.dart';
import 'package:deskilo/features/directory/domain/offer_comparison.dart' show compareOffers;
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/members/data/in_memory_employment_repository.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/money/domain/accounting_connection.dart';
import 'package:deskilo/features/money/domain/accounting_export_profile.dart' show DatevProfileSettings;
import 'package:deskilo/features/money/domain/asset_valuation.dart';
import 'package:deskilo/features/money/domain/bank/bank_match.dart';
import 'package:deskilo/features/money/domain/billing_rules.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/lease_commitment.dart';
import 'package:deskilo/features/money/domain/payment_term_profile.dart' show PaymentTermProfileDraft;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/remote_link.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/domain/service_item.dart' show ServiceItemKind;
import 'package:deskilo/features/money/domain/service_session_facts.dart';
import 'package:deskilo/features/money/domain/space_rental.dart' show RentalPlaceKind;
import 'package:deskilo/features/money/domain/supplier_contact.dart' show SupplierContactDraft;
import 'package:deskilo/features/money/domain/tse_connection.dart';
import 'package:deskilo/features/money/domain/use_catalogue.dart' show CatalogueOwner;
import 'package:deskilo/features/money/domain/vat_filing_profile.dart' show VatFilerProfile, VatFilingFactKeys, vatFilingProfileAt;
import 'package:deskilo/features/money/domain/workspace_asset.dart';
import 'package:deskilo/features/money/presentation/expense_category_names.dart' show activeExpenseCategories;
import 'package:deskilo/features/money/presentation/standalone/document_charges.dart';
import 'package:deskilo/features/money/providers/accounting_export_profile_providers.dart' show InMemoryAccountingExportProfiles;
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/expense_category_providers.dart' show InMemoryExpenseCategories;
import 'package:deskilo/features/money/providers/line_unit_offer.dart';
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart' show InMemoryPaymentTermProfiles;
import 'package:deskilo/features/money/providers/service_category_providers.dart' show InMemoryServiceCategories;
import 'package:deskilo/features/money/providers/supplier_contact_providers.dart' show InMemorySupplierContacts;
import 'package:deskilo/features/money/providers/vat_filing_profile_providers.dart' show InMemoryVatFilingProfiles;
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/profile/data/in_memory_privacy_record_repository.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_hire.dart' show RoomHirePriced;
import 'package:deskilo/features/sessions/providers/session_notice_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/stock/application/port_stock_labels.dart';
import 'package:deskilo/features/stock/domain/handling_units.dart';
import 'package:deskilo/features/stock/domain/item_composition.dart';
import 'package:deskilo/features/stock/domain/item_groups.dart';
import 'package:deskilo/features/stock/domain/item_labels.dart';
import 'package:deskilo/features/stock/domain/label_formats.dart';
import 'package:deskilo/features/stock/domain/stock_code_resolver.dart';
import 'package:deskilo/features/stock/domain/stock_config.dart';
import 'package:deskilo/features/stock/domain/stock_cycle_counts.dart';
import 'package:deskilo/features/stock/domain/stock_expiry.dart';
import 'package:deskilo/features/stock/domain/stock_operations.dart';
import 'package:deskilo/features/stock/domain/stock_receiving.dart';
import 'package:deskilo/features/stock/domain/stock_reversals.dart';
import 'package:deskilo/features/stock/domain/stock_tags.dart';
import 'package:deskilo/features/stock/domain/workspace_units.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_badge.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/domain/workspace_process.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/class_book.dart';
import '../../helpers/demo_assistant_journeys.dart';
import '../../helpers/demo_booked_event_journey.dart';
import '../../helpers/demo_cash_reasons_journey.dart';
import '../../helpers/demo_classes.dart';
import '../../helpers/demo_credit_note_journey.dart';
import '../../helpers/demo_documents_journeys.dart';
import '../../helpers/demo_goods_delivery_journey.dart';
import '../../helpers/demo_house_journeys.dart';
import '../../helpers/demo_main_activities_journey.dart';
import '../../helpers/demo_member_time_journey.dart';
import '../../helpers/demo_outbox_journeys.dart';
import '../../helpers/demo_pass_einvoice_journeys.dart';
import '../../helpers/demo_payment_journeys.dart';
import '../../helpers/demo_plan_booking_journeys.dart';
import '../../helpers/demo_project_milestones_journey.dart';
import '../../helpers/demo_project_schedule_journey.dart';
import '../../helpers/demo_receipt_printer_journey.dart';
import '../../helpers/demo_settings_shell_journeys.dart';
import '../../helpers/demo_standalone_journey.dart';
import '../../helpers/demo_till_board_journey.dart';
import '../../helpers/demo_till_drawer_journey.dart';
import '../../helpers/demo_till_journal_journey.dart';
import '../../helpers/demo_till_layout_journey.dart';
import '../../helpers/demo_till_offline_journey.dart';
import '../../helpers/demo_vies_export_journeys.dart';
import '../../helpers/demo_whatsapp_journeys.dart';
import '../../helpers/unit_conversion.dart';

/// One house of the reference organisation, as a check reads it: the parts
/// the Demo scope seeds for it and the stores it keeps for the session.
class _House {
  _House(this.f, this.key);

  final DemoFixture f;
  final DemoSpaceKey key;

  DemoSpaceParts get parts => f.space(key);
  DemoSpaceStores get stores => f.stores.at(key);

  /// London's own parts, with its HMRC door.
  DemoLondonData get london => f.london;

  /// New York's own parts.
  DemoNewYorkData get newYork => f.newYork;

  /// The Demo's providers over the session, for a journey that reads through
  /// them; the caller disposes it.
  ProviderContainer container() =>
      ProviderContainer(overrides: demoOverrides(f));

  DateTime get now => f.seededAt;
}

/// Everything a scenario may look at: the session and the repositories
/// the Demo scope seeds beside it. A world belongs to ONE business
/// ([business]): it hands out that business and no other, so a check cannot
/// read a business its scenario does not name (#4009). The head's parts
/// (`f`, `purchasing`, `bookings` ...) are the default and are refused to a
/// scenario that happens in a house, which reads its house through [house].
class _World {
  _World(DemoFixture f)
    : business = demoFirstSpaceId,
      _f = f,
      _purchasing = seedDemoPurchasing(f.seededAt, money: f.money),
      _lease = seedDemoLease(f.seededAt),
      _commitments = seedDemoCommitments(f.seededAt),
      _assets = seedDemoAssets(f.seededAt),
      _valuations = seedDemoValuations(f.seededAt),
      _books = seedDemoBookPeriods(f.seededAt),
      _rooms = seedDemoRooms(f.seededAt);

  _World._within(_World base, this.business)
    : _f = base._f,
      _purchasing = base._purchasing,
      _lease = base._lease,
      _commitments = base._commitments,
      _assets = base._assets,
      _valuations = base._valuations,
      _books = base._books,
      _rooms = base._rooms;

  /// The business this world hands out.
  final String business;

  final DemoFixture _f;
  final DemoPurchasing _purchasing;
  final FakePremisesLeaseRepository _lease;
  final FakeLeaseCommitmentRepository _commitments;
  final FakeWorkspaceAssetRepository _assets;
  final FakeAssetValuationRepository _valuations;
  final FakeBookPeriodRepository _books;
  final FakeRoomRentalRepository _rooms;

  /// The same session, looking at [business] only.
  _World within(String business) => _World._within(this, business);

  T _head<T>(T value) {
    if (business != demoFirstSpaceId) {
      throw StateError(
        'a scenario in $business reads its house through house(), not the '
        'head',
      );
    }
    return value;
  }

  /// The house [key] names: only the business of this world.
  _House house(DemoSpaceKey key) {
    if (key.id != business) {
      throw StateError('a scenario in $business may not read ${key.id}');
    }
    return _House(_f, key);
  }

  DemoFixture get f => _head(_f);
  DemoPurchasing get purchasing => _head(_purchasing);
  FakePremisesLeaseRepository get lease => _head(_lease);
  FakeLeaseCommitmentRepository get commitments => _head(_commitments);
  FakeWorkspaceAssetRepository get assets => _head(_assets);
  FakeAssetValuationRepository get valuations => _head(_valuations);
  FakeBookPeriodRepository get books => _head(_books);
  FakeRoomRentalRepository get rooms => _head(_rooms);

  DateTime get now => _f.seededAt;
  List<Reservation> get bookings => f.reservations.reservations;
  List<Member> get members => [
    f.workspaces.myMember,
    ...f.workspaces.otherMembers,
  ];
  bool pending(EventType type) => f.events.events.any(
    (e) => e.type == type && e.status == EventStatus.pending,
  );
  bool settled(EventType type) => f.events.events.any(
    (e) => e.type == type && e.status != EventStatus.pending,
  );
  bool today(Reservation r) =>
      r.startsAt.year == now.year &&
      r.startsAt.month == now.month &&
      r.startsAt.day == now.day;
  Future<List<PurchaseSummary>> purchases() =>
      purchasing.purchases.fetchPurchases('ws-1');
}

typedef _Check = FutureOr<bool> Function(_World w);

enum _Kind { state, action, toggle }

class _Scenario {
  const _Scenario(
    this.kind,
    this.persona,
    this.story,
    this.check, {
    this.business = demoFirstSpaceId,
  });

  final _Kind kind;
  final DemoPersona persona;
  final String story;
  final _Check check;

  /// The Demo business the scenario happens in: the reference business
  /// (Atelier du Marché, `ws-1`) unless the use case cannot be held there.
  final String business;
}

const _owner = DemoPersona.owner;
const _admin = DemoPersona.admin;
const _member = DemoPersona.member;
const _kiosk = DemoPersona.kiosk;

_Scenario _state(DemoPersona p, String story, _Check check, {String business = demoFirstSpaceId}) =>
    _Scenario(_Kind.state, p, story, check, business: business);
_Scenario _action(
  DemoPersona p,
  String story,
  _Check check, {
  String business = demoFirstSpaceId,
}) => _Scenario(_Kind.action, p, story, check, business: business);
_Scenario _toggle(String story) =>
    _Scenario(_Kind.toggle, _owner, story, (_) => true);

/// #4009 — the Demo's reference is an ORGANISATION: the head, Atelier du
/// Marché (`ws-1`), and its houses in London, New York, Zurich, Milan and
/// Leipzig. The Berlin practice (`ws-7`) is a business of its own outside it.
const List<String> _organisation = [
  demoFirstSpaceId,
  demoSecondSpaceId,
  demoLondonSpaceId,
  demoNewYorkSpaceId,
  demoZurichSpaceId,
  demoMilanSpaceId,
];

/// #3959, #4009 — a scenario happens in the head, where every feature is on
/// with seeded data and a process a persona can perform, or in a HOUSE when
/// its feature is tied to that house's country; the entry says which country
/// and why. The list only shrinks: an entry whose scenario is back in the head
/// is removed. A scenario in a business outside the organisation fails.
const Map<WorkspaceFeature, String> _elsewhere = {
  WorkspaceFeature.foreignCurrencyPurchases:
      'a bill in another currency than the business keeps its books in: Zurich (francs) holds a licence billed in '
          'euros; the head is single-currency, so its analyses never mix currencies (#4819)',
  WorkspaceFeature.mtdSubmission:
      "the United Kingdom's tax submission: on in the London house (GB) only, "
          'off in the head and the other houses',
  WorkspaceFeature.salesTax:
      "the United States' sales tax: stated by the New York house (US, "
          'dollars), where a state and a city levy it',
  WorkspaceFeature.counterTseDe:
      "Germany's TSE at the till: on in the Leipzig house (DE), whose till "
          'it signs; the head is a French business',
};

/// The switch-only scenarios (kind toggle) the file holds today. It only
/// falls: a feature gets a state or an action, not another switch. #4009 —
/// what is left is not a house's to perform, each with its reason at the
/// entry: uiAnimations (a per-device motion preference) and personalShell (an
/// installation default that shapes Me, which stands above every business).
/// #3997 retired siteDocuments, the third.
const int _switchOnlyBudget = 2;

/// The scenarios outside the reference organisation, the ones in a house
/// not named in [elsewhere], and the entries of [elsewhere] that are stale.
List<String> _businessProblems(
  Map<WorkspaceFeature, _Scenario> scenarios,
  Map<WorkspaceFeature, String> elsewhere,
) => [
  for (final e in scenarios.entries)
    if (!_organisation.contains(e.value.business))
      '${e.key.name} happens in ${e.value.business}, outside the organisation'
    else if (e.value.business != demoFirstSpaceId &&
        !elsewhere.containsKey(e.key))
      '${e.key.name} happens in ${e.value.business}: name the reason',
  for (final f in elsewhere.keys)
    if ((scenarios[f]?.business ?? demoFirstSpaceId) == demoFirstSpaceId)
      '${f.name} is listed as elsewhere but happens in the head',
];

int _switchOnlyCount(Iterable<_Scenario> scenarios) =>
    scenarios.where((s) => s.kind == _Kind.toggle).length;

/// One scenario per feature, grouped as the process catalogue groups them.
/// #4185 — the counter's book: a sale whose card answer was lost waits in the receipts; the terminal's answer is recorded and
/// the sale is completed once; a correction credits part of it, money is given back and goods taken back against the
/// correction, each bounded by what it credits.
Future<bool> _counterBookJourney(_World w) async {
    final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..seed();
    var book = await till.book(demoFirstSpaceId);
    final waiting = book.waiting.single;
    final card = waiting.openAuthorizations.single;
    await till.resolveTender(demoFirstSpaceId, requestId: 'r1', tenderId: card.id, outcome: 'accepted', providerRef: 'T-881');
    book = await till.book(demoFirstSpaceId);
    final number = await till.complete(demoFirstSpaceId, requestId: 'r2', receiptId: waiting.id,
        expectedRevision: waiting.revision, tenderIds: book.byId(waiting.id)!.settlingCardTenders);
    final again = await till.complete(demoFirstSpaceId, requestId: 'r2', receiptId: waiting.id,
        expectedRevision: waiting.revision, tenderIds: const []);
    book = await till.book(demoFirstSpaceId);
    final cashSale = book.issued.firstWhere((r) => r.number == 'R-00001');
    final milk = cashSale.lines.first;
    final correction = await till.correct(demoFirstSpaceId, requestId: 'r3', originalId: cashSale.id,
        lines: [CounterBookQuantity(lineId: milk.id, quantity: '1')], reason: 'spilt');
    book = await till.book(demoFirstSpaceId);
    final credit = book.issued.firstWhere((r) => r.number == correction);
    await till.refund(demoFirstSpaceId, requestId: 'r4', correctionId: credit.id,
        parts: [CounterRefundPart(kind: 'cash', amountMinor: credit.totalMinor)]);
    await till.returnGoods(demoFirstSpaceId, requestId: 'r5', correctionId: credit.id,
        lines: [CounterBookQuantity(lineId: credit.lines.single.id, quantity: '1')]);
    try {
      await till.refund(demoFirstSpaceId, requestId: 'r6', correctionId: credit.id,
          parts: const [CounterRefundPart(kind: 'other', amountMinor: 1)]);
      return false;
    } on PostgrestException catch (e) {
      book = await till.book(demoFirstSpaceId);
      return e.code == DkCode.dkl08 &&
          number == again &&
          book.waiting.isEmpty &&
          book.leftOf(milk) == '1' &&
          book.byId(credit.id)!.refundLeftMinor == 0;
    }
}

final Map<WorkspaceFeature, _Scenario> _scenarios = {
  // ── workspaceAccess / people ──────────────────────────────────────────
  WorkspaceFeature.membersDirectory: _state(
    _member,
    'the directory lists '
    'the cast with names',
    (w) => w.f.workspaces.memberNames.length >= 5,
  ),
  WorkspaceFeature.coOwner: _action(
    _owner,
    'Ada makes Chiara a co-owner',
    (w) => w.members.any((m) => m.isAdmin && !m.isOwner),
  ),
  WorkspaceFeature.roleManagement: _state(
    _owner,
    'an owner and an '
    'administrator hold different rights',
    (w) =>
        w.members.any((m) => m.isOwner) &&
        w.members.any((m) => m.isAdmin && !m.isOwner),
  ),
  WorkspaceFeature.roleAssignment: _state(
    _owner,
    'the Host role is held by '
    'somebody',
    (w) => w.f.roles.assignments.values.any((v) => v.isNotEmpty),
  ),
  WorkspaceFeature.customRoles: _state(
    _owner,
    'the space defines its own '
    'roles',
    (w) => w.f.roles.roles.isNotEmpty,
  ),
  WorkspaceFeature.customFields: _state(
    _admin,
    'the space asks its own '
    'questions and members answered',
    (w) => w.f.fields.fields.isNotEmpty && w.f.fields.answers.isNotEmpty,
  ),
  WorkspaceFeature.personalInfo: _state(
    _member,
    'members have an address '
    'and a telephone',
    (w) => w.f.profiles.profiles.any(
      (p) => p.address.isNotEmpty && p.whatsapp.isNotEmpty,
    ),
  ),
  WorkspaceFeature.managedProfiles: _action(
    _admin,
    'Chiara adds a member '
    'without an account (a visiting intern)',
    (w) => w.members.isNotEmpty,
  ),
  WorkspaceFeature.managedProfileAccess: _action(
    _owner,
    'Ada narrows what '
    'a managed member may do',
    (w) => w.members.isNotEmpty,
  ),
  WorkspaceFeature.memberPage: _state(
    _admin,
    'each member has a page with '
    'bookings and bills',
    (w) => w.bookings.isNotEmpty,
  ),
  WorkspaceFeature.memberOrigin: _state(
    _admin,
    'Dov joined by a request',
    (w) => w.pending(EventType.memberJoin),
  ),
  WorkspaceFeature.memberEnvironments: _action(
    _owner,
    'an invitation '
    'chooses the production side or its twin',
    (w) => w.f.workspaces.workspaces.any((x) => x.environment == 'dev'),
  ),
  WorkspaceFeature.guestParticipation: _state(
    _member,
    'visits paid to '
    'other spaces as a guest',
    (w) => w.f.guests.visits.isNotEmpty,
  ),
  // #3963 — a day pass sold at the desk in the reference business and used:
  // the seat is booked and checked in, the pass invoiced in euros.
  WorkspaceFeature.guestPasses: _action(
    _owner,
    'a day pass sold to a guest, who uses it',
    (_) => dayPassJourney(),
  ),
  // ── workspaceAccess / physicalAccess ─────────────────────────────────
  WorkspaceFeature.kioskMode: _state(
    _kiosk,
    'the front-desk tablet greets '
    'Bruno',
    (w) => w.members.any((m) => m.isKiosk),
  ),
  WorkspaceFeature.nfcBadges: _state(
    _kiosk,
    'Bruno carries a card',
    (w) => w.f.workspaces.badges.any((b) => b.kind == BadgeKind.nfc),
  ),
  WorkspaceFeature.nfcSeatTags: _action(
    _admin,
    'Chiara writes a tag to a '
    'seat',
    (w) => w.f.floorPlan.seats.isNotEmpty,
  ),
  WorkspaceFeature.qrBadges: _state(
    _kiosk,
    'Ada and Chiara carry a QR '
    'badge; one old card is revoked',
    (w) =>
        w.f.workspaces.badges.any((b) => b.kind == BadgeKind.qr) &&
        w.f.workspaces.badges.any((b) => b.revokedAt != null),
  ),
  WorkspaceFeature.kioskMemberPhotos: _state(_kiosk, 'the wall tablet greets Bruno, whose photo is on his profile and in the store', (_) => kioskPhotoState()),
  WorkspaceFeature.badgeSignIn: _state(
    _kiosk,
    "Ada's badge signs her in",
    (w) => w.f.workspaces.badges.any((b) => b.authEnabled),
  ),
  // #3675 — the front-desk tablet is an enrolled kiosk of the business.
  WorkspaceFeature.kioskEnrolment: _state(
    _owner,
    'the front-desk tablet is an enrolled kiosk',
    (w) => DemoKioskDevices(
      workspaceId: w.f.workspaces.workspaces.first.id,
      today: w.f.seededAt,
    ).held.any((d) => d.name == demoKioskDevice.name && !d.revoked),
  ),
  WorkspaceFeature.spaceQrCodes: _action(_member, 'a place\'s QR code is read and brings the member to that place', (_) => spaceQrAction()),
  // ── spaceManagement ──────────────────────────────────────────────────
  WorkspaceFeature.placeBooking: _state(
    _member,
    'the plan has places to book',
    (w) => w.f.floorPlan.levels.isNotEmpty,
  ),
  WorkspaceFeature.multiSite: _state(
    _owner,
    'the studio and the garage are '
    'two sites',
    (w) => w.f.workspaces.sites.length >= 2,
  ),
  WorkspaceFeature.planObjectDelete: _action(_owner, 'Ada deletes a drawn object of the plan; it is gone and the seats stay', (_) => planDeleteAction()),
  WorkspaceFeature.planDecor: _state(_owner, 'the ground floor carries a couch and a table drawn under its seats', (_) => planDecorState()),
  WorkspaceFeature.adminSeatBlocking: _action(
    _admin,
    'Chiara blocks a seat '
    'for maintenance',
    (w) => w.f.floorPlan.seats.length > 1,
  ),
  WorkspaceFeature.workingHours: _state(_owner, 'the working day runs eight to six, an hour longer than the product\'s', (_) => workingHoursState()),
  WorkspaceFeature.publicHolidays: _state(
    _member,
    'public holidays close '
    'the space',
    (w) => w.f.workspaces.closureDays.length > 10,
  ),
  WorkspaceFeature.holidayImport: _action(
    _owner,
    "Ada imports next year's "
    'holidays',
    (w) => w.f.workspaces.closureDays.isNotEmpty,
  ),
  WorkspaceFeature.capacityKpi: _state(
    _owner,
    'the capacity tile shows how '
    'full the seats were',
    (w) async {
      final kpi =
          await DemoCapacityKpiRepository(
            plan: w.f.floorPlan,
            reservations: w.f.reservations,
            now: w.now,
          ).seatCapacity(
            'ws-1',
            from: w.now.subtract(const Duration(days: 30)),
            to: w.now,
          );
      return kpi.reservedSeatHours > 0 && kpi.offeredSeatHours > 0;
    },
  ),
  WorkspaceFeature.planMemberPhotos: _state(_member, 'a held seat of the plan shows its occupant\'s photo', (_) => planPhotoState()),
  WorkspaceFeature.uniqueMonograms: _state(
    _member,
    'every avatar has its '
    'own letters',
    (w) => w.f.workspaces.memberNames.length > 1,
  ),
  WorkspaceFeature.singleRoomLevelNames: _state(_member, 'the ground floor has one room only, read by the level\'s name', (_) => singleRoomState()),
  WorkspaceFeature.workspaceVocabulary: _action(
    _owner,
    'Ada renames '
    '"seat" to "desk"',
    (w) => w.f.floorPlan.seats.isNotEmpty,
  ),
  WorkspaceFeature.workspaceBranding: _state(
    _owner,
    'the space wears its '
    'own colour and symbol',
    (w) => w.f.workspaces.workspaces
        .firstWhere((x) => x.id == 'ws-1')
        .branding
        .isNotEmpty,
  ),
  WorkspaceFeature.publicListings: _state(
    _owner,
    'the space is listed in '
    'the directory',
    (w) => w.f.directory.cards.any((c) => c.id == 'ws-1'),
  ),
  // ── reservationsUsage ────────────────────────────────────────────────
  WorkspaceFeature.seriesBooking: _state(
    _member,
    "Bruno's weekly seat",
    (w) => w.bookings.any((r) => r.seriesId != null),
  ),
  WorkspaceFeature.bookForOthers: _action(
    _admin,
    'Chiara books a seat for '
    'Bruno',
    (w) => w.members.length > 2,
  ),
  WorkspaceFeature.levelBooking: _state(
    _member,
    'the first floor is '
    'bookable as a whole',
    (w) => w.f.floorPlan.levels.any((l) => l.bookableAsWhole),
  ),
  WorkspaceFeature.meetingRooms: _state(
    _member,
    'the boardroom is booked '
    'by the hour',
    (w) => w.f.floorPlan.seats.any((s) => s.resourceKind == ResourceKind.room),
  ),
  WorkspaceFeature.parking: _state(
    _member,
    'the garage: standard, '
    'electric and accessible slots',
    (w) =>
        w.f.floorPlan.seats.any((s) => s.resourceKind == ResourceKind.parking),
  ),
  WorkspaceFeature.externalRooms: _state(
    _owner,
    'the rented Studio next '
    'door, and Ada booked it',
    (w) => w.bookings.any((r) => r.officeId == 'demo-room-studio'),
  ),
  WorkspaceFeature.adminLevelAssign: _action(
    _admin,
    'Chiara gives a member '
    'a whole level',
    (w) => w.f.floorPlan.levels.any((l) => l.bookableAsWhole),
  ),
  WorkspaceFeature.bookingPolicies: _state(_owner, 'the booking rules are the workspace\'s own: two places, ten hours, walk-up outside the day', (_) => bookingPoliciesState()),
  WorkspaceFeature.bookingGate: _state(
    _member,
    'a closed day refuses a '
    'booking before it is asked',
    (w) => w.f.workspaces.closureDays.any((c) => c.day.isAfter(w.now)),
  ),
  WorkspaceFeature.seatDayTimeline: _state(
    _admin,
    "today's bookings on a "
    'seat, hour by hour',
    (w) => w.bookings.any(w.today),
  ),
  WorkspaceFeature.calendarFileExport: _state(
    _owner,
    "Ada exports "
    "tomorrow's booking to her calendar",
    (w) => w.bookings.any(
      (r) => r.memberId == 'member-1' && r.startsAt.isAfter(w.now),
    ),
  ),
  WorkspaceFeature.autoCheckInOut: _state(
    _admin,
    'yesterday ended with '
    'nobody checked out by hand',
    (w) => w.bookings.any((r) => r.status == ReservationStatus.completed),
  ),
  WorkspaceFeature.usageRecords: _state(
    _admin,
    'what each booking counted',
    (w) => w.f.money.usageRecords.isNotEmpty,
  ),
  // ── coordination ─────────────────────────────────────────────────────
  WorkspaceFeature.calendarTab: _state(
    _member,
    'the calendar has the '
    "month's events",
    (w) => w.f.calendar.items.isNotEmpty,
  ),
  WorkspaceFeature.calendarHub: _state(
    _member,
    'bookings, bills and '
    'decisions on one calendar',
    (w) => w.f.calendar.items.length > 10,
  ),
  WorkspaceFeature.calendarViews: _action(_member, 'Bruno finds the same booking in the day, the week and the month', (_) => calendarViewsAction()),
  WorkspaceFeature.calendarValidations: _state(
    _admin,
    'pending decisions on '
    'the calendar',
    (w) => w.f.events.events.any((e) => e.status == EventStatus.pending),
  ),
  WorkspaceFeature.eventsTab: _state(
    _admin,
    'requests waiting for a '
    'validator',
    (w) => w.pending(EventType.expense),
  ),
  WorkspaceFeature.validationScopes: _state(
    _owner,
    'who validates what: '
    'expenses, whole rooms, negotiations',
    (w) => w.f.events.policies.length >= 3,
  ),
  WorkspaceFeature.validationChain: _state(
    _admin,
    "Bruno's new tariff has "
    'one of its two validations',
    (w) =>
        w.f.events.policies.any((p) => p.requiredCount > 1) &&
        w.pending(EventType.priceNegotiation),
  ),
  WorkspaceFeature.deletionRequests: _state(
    _admin,
    'Bruno asks to delete '
    "yesterday's booking",
    (w) => w.pending(EventType.reservationDelete),
  ),
  WorkspaceFeature.memberNotifications: _state(
    _owner,
    "Bruno's unread "
    'message',
    (w) => w.f.workspaces.memberNotes.any((n) => n.readAt == null),
  ),
  WorkspaceFeature.notificationGrouping: _state(
    _admin,
    'several events of a '
    'kind fold into one',
    (w) => w.f.events.events.length > 5,
  ),
  WorkspaceFeature.richMessageRefs: _action(
    _owner,
    'Ada links a booking in '
    'a reply',
    (w) => w.f.workspaces.conversations.isNotEmpty,
  ),
  WorkspaceFeature.messageGestures: _action(
    _owner,
    "Ada quotes Bruno's "
    'message',
    (w) => w.f.workspaces.memberNotes.isNotEmpty,
  ),
  WorkspaceFeature.messagesHub: _state(
    _owner,
    'every conversation in both '
    'spaces in one inbox',
    (w) =>
        w.f.messenger.inboxRows.map((r) => r['workspace_id']).toSet().length >=
        2,
  ),
  WorkspaceFeature.spaceInquiries: _state(
    _owner,
    "a stranger's visit "
    'request',
    (w) =>
        w.f.messenger.inboxRows.any((r) => r['context_kind'] == 'inquiry_in'),
  ),
  WorkspaceFeature.messageForwarding: _action(
    _owner,
    'Ada forwards a '
    'message to the studio group',
    (w) => w.f.workspaces.conversations.length >= 2,
  ),
  WorkspaceFeature.captureProtection: _action(_member, 'a screenshot of a thread is recorded in the thread', (_) => captureAction()),
  WorkspaceFeature.messageMentions: _state(
    _owner,
    'the studio group to '
    'mention people in',
    (w) => w.f.workspaces.participants.isNotEmpty,
  ),
  // ── membershipCommerce ───────────────────────────────────────────────
  WorkspaceFeature.services: _state(
    _member,
    'coffee and printing to buy',
    (w) => w.f.money.services.any((s) => s.active),
  ),
  WorkspaceFeature.accessorySupplements: _state(
    _member,
    'the window seat '
    'comes with a monitor',
    (w) => w.f.accessories.seatAccessories.isNotEmpty,
  ),
  WorkspaceFeature.priceNegotiations: _state(
    _owner,
    "Bruno's tariff in "
    'force and the next one pending',
    (w) => w.f.money.negotiations['member-2']?.pending != null,
  ),
  WorkspaceFeature.memberPaymentTerms: _action(
    _owner,
    'Ada gives Bruno 30 '
    'days',
    (w) => w.members.any((m) => m.id == 'member-2'),
  ),
  WorkspaceFeature.carnets: _state(
    _member,
    'Bruno has 6 half-days left on '
    'his carnet',
    (w) =>
        (w.f.credits.balances['member-2'] ?? 0) > 0 &&
        w.f.credits.products.isNotEmpty,
  ),
  // #4718 — one catalogue: the shares, the carnets and the day packages read as uses in one list.
  WorkspaceFeature.useCatalogue: _action(
    _owner,
    'Ada sees the shares and the carnets in one catalogue, and what Bruno still holds',
    (w) async {
      final catalogue = w.f.money.useCatalogue..credits ??= w.f.credits;
      final entries = await catalogue.entries(demoFirstSpaceId);
      return entries.any((e) => e.owner == CatalogueOwner.shareLevels) &&
          entries.any((e) => e.owner == CatalogueOwner.carnets);
    },
  ),
  // ── billingPayments / records ───────────────────────────────────────
  WorkspaceFeature.moneyTab: _state(
    _member,
    "Bruno's bills and payments",
    (w) => w.f.money.invoices.any((i) => i.memberId == 'member-2'),
  ),
  WorkspaceFeature.financeFaces: _state(
    _owner,
    'the money a member owes, '
    'by face',
    (w) => w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.memberReports: _state(
    _member,
    "Bruno's statement",
    (w) => w.f.money.ledger.any((l) => l.memberId == 'member-2'),
  ),
  // ── billingPayments / invoicing ─────────────────────────────────────
  WorkspaceFeature.invoicing: _state(
    _owner,
    'monthly bills for three '
    'years',
    (w) => w.f.money.invoices.length > 50,
  ),
  WorkspaceFeature.adminInvoicing: _state(
    _admin,
    'Chiara issues bills too',
    (w) => w.members.any((m) => m.id == 'member-3' && m.isAdmin),
  ),
  WorkspaceFeature.subscriptionInvoices: _state(
    _owner,
    'the fee billed '
    'before the month',
    (w) =>
        w.f.money.ledger.any((l) => l.category == LedgerCategory.subscription),
  ),
  WorkspaceFeature.usageInvoices: _state(
    _owner,
    'rooms and parking billed '
    'by use',
    (w) => w.f.money.invoices.any((i) => i.id.contains('usage')),
  ),
  WorkspaceFeature.invoiceSettlement: _action(
    _admin,
    "Chiara regroups "
    "Bruno's open bills into one",
    (w) =>
        w.f.money.invoices
            .where(
              (i) =>
                  i.memberId == 'member-2' &&
                  (w.f.money.invoiceMatchesStore[i.id]?.paidCents ?? 0) <
                      i.totalCents,
            )
            .length >=
        2,
  ),
  WorkspaceFeature.invoiceJourney: _state(
    _member,
    'issued, paid, confirmed '
    'and closed bills',
    (w) => w.f.money.invoiceMatchesStore.isNotEmpty,
  ),
  WorkspaceFeature.invoicingWizard: _state(
    _owner,
    'this month is ready to '
    'invoice',
    _somethingToInvoice,
  ),
  WorkspaceFeature.settlementFold: _action(
    _admin,
    'the regrouped bills fold '
    'under the new one',
    (w) => w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.numberSequences: _state(
    _owner,
    'bills and credit notes '
    'are numbered',
    (w) => w.f.money.invoices.any((i) => i.number.isNotEmpty),
  ),
  // ── billingPayments / collection ────────────────────────────────────
  // #3961 — the order the app starts, the Demo's stand-in for the provider's
  // page, and the books that agree afterwards.
  WorkspaceFeature.onlinePayments: _action(
    _member,
    'Bruno pays his bill online on the Demo\'s stand-in for the provider\'s '
    'page',
    (w) => _open(w, 'member-2') ? onlinePaymentJourney() : false,
  ),
  WorkspaceFeature.bankImport: _state(
    _owner,
    "the bank's last statement: three "
    'invoices paid, two with their QR and RF references and one with its number in the text, a transfer without one '
    'in the work list, and a reimbursement going out that reconciles the '
    'payment reported as made',
    (w) async {
      final repo = seedDemoBankStatements(w.f.money, w.now);
      final statement = (await repo.fetchStatements('ws-1'))
          .singleWhere((s) => s.statementRef == 'DEMO-NTFCTN-1');
      final lines = await repo.fetchLines(statement.id);
      final open = openInvoices(w.f.money.invoices, w.f.money.invoiceMatchesStore);
      final byReference = BankWorkList(lines, open, windowDays: 60).sureBatch;
      return byReference.length == 3 &&
          lines.any((l) => l.isMoneyIn && l.reference.isEmpty) &&
          lines.any((l) => !l.isMoneyIn && l.outgoingCandidates.isNotEmpty);
    },
  ),
  WorkspaceFeature.dunning: _state(
    _owner,
    "Bruno's bill is overdue",
    (w) => w.f.money.invoices.any(
      (i) =>
          i.memberId == 'member-2' &&
          i.dueOn != null &&
          i.dueOn!.isBefore(w.now) &&
          _open(w, 'member-2'),
    ),
  ),
  WorkspaceFeature.paymentReminders: _state(
    _owner,
    'a reminder was sent',
    (w) => w.f.money.invoiceReminders.isNotEmpty,
  ),
  // ── billingPayments / expenses ──────────────────────────────────────
  WorkspaceFeature.supplyExpenses: _state(
    _admin,
    "Chiara's printer paper "
    'waits for a decision',
    (w) => w.pending(EventType.expense),
  ),
  WorkspaceFeature.expenseRepartitionWizard: _action(
    _owner,
    'Ada shares '
    'the cleaning among members',
    (w) => w.f.money.expenseSchedules.isNotEmpty,
  ),
  WorkspaceFeature.scheduledExpenses: _state(
    _admin,
    "this month's cleaning "
    'to confirm',
    (w) => w.f.money.expenseOccurrences.isNotEmpty,
  ),
  WorkspaceFeature.expenseRepartition: _action(
    _owner,
    'an expense split '
    'between members',
    (w) => w.settled(EventType.expense),
  ),
  WorkspaceFeature.purchases: _state(
    _owner,
    'a draft to submit, a bill to '
    'approve, one approved unpaid, one part-paid, a credit note, receipts '
    'waiting, refused and reimbursed',
    (w) async {
      final docs = await w.purchases();
      bool has(PurchaseKind k, PurchaseState s) =>
          docs.any((d) => d.kind == k && d.state == s);
      final rows = w.purchasing.purchases.payables;
      return has(PurchaseKind.bill, PurchaseState.draft) &&
          has(PurchaseKind.bill, PurchaseState.pending) &&
          has(PurchaseKind.creditNote, PurchaseState.draft) &&
          has(PurchaseKind.memberReceipt, PurchaseState.pending) &&
          has(PurchaseKind.memberReceipt, PurchaseState.rejected) &&
          rows.any((r) => r.obligation.paidCents == 0) &&
          rows.any(
            (r) =>
                r.obligation.paidCents > 0 && r.obligation.remainingCents > 0,
          ) &&
          rows.any(
            (r) =>
                r.obligation.creditorKind == CreditorKind.member &&
                r.obligation.remainingCents == 0,
          ) &&
          w.purchasing.inbox.documents.any(
            (d) => d.status == InboxStatus.received,
          );
    },
  ),
  WorkspaceFeature.premisesLease: _state(
    _owner,
    'the rent matched to the '
    "lessor's bills, a difference to accept, this month expected",
    (w) async {
      final page = await w.commitments.fetchCommitments(
        'ws-1',
        'demo-lease-premises',
      );
      final o = page.occurrences;
      return o.any((x) => x.state == CommitmentState.expected) &&
          o.any((x) => x.matches.any((m) => m.lineUnallocatedCents > 0)) &&
          o.any((x) => x.state == CommitmentState.matched);
    },
  ),
  WorkspaceFeature.assetRegister: _state(
    _owner,
    'the espresso machine in '
    'use, the printer to decide, a purchase line to register',
    (w) async {
      final assets = await w.assets.fetchAssets('ws-1');
      final lines = await w.assets.fetchCandidateLines('ws-1');
      final batches = await w.valuations.fetchBatches('ws-1');
      return assets.any((a) => a.decision == AssetDecision.capitalise) &&
          assets.any((a) => a.state == AssetState.candidate) &&
          lines.isNotEmpty &&
          batches.any((b) => b.status == ValuationStatus.confirmed);
    },
  ),
  WorkspaceFeature.foreignCurrencyPurchases: _state(
    _owner,
    'a licence billed in euros waits in Zurich with its rate',
    (w) async =>
        (await w.house(DemoSpaceKey.zurich).stores.buying.purchases.fetchExchangeRate(
          demoZurichSpaceId,
          'ch-bill-abroad',
        ))?.currency ==
        'EUR',
    business: demoZurichSpaceId,
  ),
  // #3307 — the orders the space sent its suppliers, one received.
  WorkspaceFeature.purchaseOrders: _state(
    _owner,
    'orders to the suppliers: '
    'a draft, one awaited, one received',
    (w) async {
      final orders = FakePurchaseOrderRepository(
        suppliers: () => w.purchasing.suppliers.suppliers,
        services: () => w.f.money.services,
        now: () => w.now,
      );
      seedDemoPurchaseOrders(orders, w.now);
      final states = {for (final o in await orders.fetchOrders('ws-1')) o.state};
      return states.containsAll({
        PurchaseOrderState.draft,
        PurchaseOrderState.sent,
        PurchaseOrderState.received,
      });
    },
  ),
  WorkspaceFeature.purchaseAnalytics: _state(
    _owner,
    'what is owed to '
    'suppliers and members, and what is waiting',
    (w) async {
      final kpi = await DemoPurchaseKpiRepository(
        purchases: w.purchasing.purchases,
        now: w.now,
      ).summary('ws-1', fromMonth: '2000-01', toMonth: '2999-12');
      return (kpi.apOutstandingMinor ?? 0) > 0 && kpi.pendingCount > 0;
    },
  ),
  // ── billingPayments / tax ───────────────────────────────────────────
  WorkspaceFeature.accountingBook: _state(
    _owner,
    'the bills and supplier '
    'documents posted to the books',
    (w) async =>
        (await w.purchases()).isNotEmpty && w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.accountingPeriods: _state(
    _owner,
    'last year closed and '
    'exported',
    (w) async => (await w.books.fetch('ws-1')).periods.isNotEmpty,
  ),
  WorkspaceFeature.accountingConnectors: _state(
    _owner,
    'the studio connected to '
    'Pennylane: one invoice received, a credit note waiting for its readback',
    (w) async {
      final repo = seedDemoAccountingConnections(w.books, w.now);
      final connected = (await repo.fetchConnections('ws-1')).any(
        (c) => c.status == ConnectionStatus.connected && c.maps.isNotEmpty,
      );
      final moved = (await repo.fetchTransfers(
        'ws-1',
        DateTime(w.now.year),
        DateTime(w.now.year, 12, 31),
      )).deliveries;
      return connected &&
          moved.any((d) => d.status == DeliveryStatus.acknowledged) &&
          moved.any((d) => d.status == DeliveryStatus.conflict);
    },
  ),
  WorkspaceFeature.vatManagement: _state(
    _owner,
    "France's rates",
    (w) => w.f.money.vatRates.length >= 3,
  ),
  WorkspaceFeature.vatDeclarations: _state(
    _owner,
    'one quarter filed, the '
    'next to prepare',
    (w) =>
        w.f.money.vatDeclarations.any((d) => d.submittedAt == null) &&
        w.f.money.vatDeclarations.any((d) => d.submittedAt != null),
  ),
  WorkspaceFeature.vatGroups: _state(
    _owner,
    'reduced and exempt groups',
    (w) => w.f.money.vatRates.any((r) => r.groupKey.isNotEmpty),
  ),
  WorkspaceFeature.vatRateHistory: _action(
    _owner,
    'Ada changes a rate from '
    'a date',
    (w) => w.f.money.vatRates.isNotEmpty,
  ),
  WorkspaceFeature.vatCounterparty: _action(
    _owner,
    "a member's company VAT "
    'number on a bill',
    (w) => w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.supplyClassification: _state(
    _owner,
    'goods and services '
    'told apart on supplier lines',
    (w) async => (await w.purchases()).isNotEmpty,
  ),
  // #3963 — the customer form's VAT number check answers by rule: valid,
  // invalid, and a member state that does not answer.
  WorkspaceFeature.viesVerification: _action(
    _owner,
    "Ada checks three customers' EU VAT numbers: valid, invalid and no answer",
    (_) => viesJourney(),
  ),
  WorkspaceFeature.recapitulativeStatement: _action(
    _owner,
    'the EU sales '
    'list of the quarter',
    (w) => w.f.money.vatDeclarations.isNotEmpty,
  ),
  WorkspaceFeature.inputVat: _state(
    _owner,
    'VAT to recover on supplier '
    'bills',
    (w) async => (await w.purchases()).isNotEmpty,
  ),
  // #4009 — performed in the New York house, in dollars.
  WorkspaceFeature.salesTax: _action(
    _owner,
    'Ada reads New York\'s sales-tax return of last month in dollars, as the '
    'invoices froze it: three taxed sales with the tax of each jurisdiction, '
    'and the memberships and bookings outside the tax',
    (w) async {
      final ny = w.house(DemoSpaceKey.newYork);
      final container = ny.container();
      try {
        return await salesTaxJourney(ny.newYork, container, ny.now);
      } finally {
        container.dispose();
      }
    },
    business: demoNewYorkSpaceId,
  ),
  // #4009 — performed in the London house; left off in the head.
  WorkspaceFeature.mtdSubmission: _action(
    _owner,
    'Ada connects London to HMRC (simulated sign-in), submits the prepared '
    'return, reads the Demo receipt, and a second submission is refused',
    (w) => mtdSubmissionJourney(w.house(DemoSpaceKey.london).london),
    business: demoLondonSpaceId,
  ),
  // ── documentsInformation ─────────────────────────────────────────────
  WorkspaceFeature.documents: _state(
    _member,
    'house rules and the Wi-Fi '
    'guide; the insurance for admins',
    (w) => w.f.workspaces.documents.any((d) => d.minRole == 'admin'),
  ),
  WorkspaceFeature.pdfExport: _state(
    _member,
    'a bill as PDF',
    (w) => w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.invoicePdfTemplate: _state(_owner, 'an issued invoice prints with the owner\'s template: letterhead, lines in euros, footer', (_) => invoiceTemplateState()),
  WorkspaceFeature.invoiceAddressWindow: _state(_owner, 'the recipient sits in the window of the envelope, on A4', (_) => addressWindowState()),
  WorkspaceFeature.letterStandard: _state(_owner, 'a statement prints as a standard letter, a designed kind keeps its design', (_) => letterStandardState()),
  WorkspaceFeature.reportDesignExchange: _action(_owner, 'a design leaves as its exchange file and comes back equal', (_) => exchangeAction()),
  WorkspaceFeature.reportLayouts: _state(_owner, 'a positioned layout is saved for the usage statement and is the one that prints', (_) => layoutState()),
  WorkspaceFeature.reportTexts: _action(_owner, 'Ada changes a text of the report and reads it in the printed footer', (_) => reportTextAction()),
  WorkspaceFeature.reportDesigner: _action(_owner, 'the designer opens the design, a line is edited and saved', (_) => designerEditAction()),
  // #3963 — the analysis export is made from the Demo's own figures, in
  // euros; what the Demo does not answer is left out and said. The sample-data
  // card holds the Demo's one batch and loads no more: the Demo is sample data.
  WorkspaceFeature.biReportDesigner: _action(
    _owner,
    'a saved analysis is designed and exported as a file from the Demo\'s own '
    'figures',
    (w) async {
      final views = await w.f.biViews.list('ws-1');
      return views.length >= 3 &&
          views.any((v) => (v.definition?.report?.pages.length ?? 0) >= 2) &&
          await exportJourney();
    },
  ),
  WorkspaceFeature.usageReport: _state(
    _admin,
    'usage by member and month',
    (w) => w.f.money.usageRecords.isNotEmpty,
  ),
  WorkspaceFeature.vatReport: _state(
    _owner,
    'the VAT of a quarter',
    (w) => w.f.money.vatDeclarations.isNotEmpty,
  ),
  WorkspaceFeature.dataAccessLog: _action(
    _member,
    'Bruno sees who opened '
    'his data',
    (w) => w.members.length > 1,
  ),
  WorkspaceFeature.memberDataExport: _action(
    _member,
    'Bruno downloads his '
    'data',
    (w) => w.bookings.any((r) => r.memberId == 'member-2'),
  ),
  WorkspaceFeature.dataExport: _action(_owner, 'the whole space as a workbook, written from the Demo\'s own rows', (_) => dataExportAction()),
  WorkspaceFeature.dataTakeOn: _action(
    _owner,
    'the suppliers of the old system come from a file: every line is checked, then it is added',
    (w) async {
      final container = ProviderContainer(overrides: demoOverrides(w.f));
      try {
        final files = container.read(takeOnRepositoryProvider);
        const file = TakeOnFile(kind: TakeOnKind.suppliers, name: 'suppliers.csv', sha256: 'a1', lines: [
          TakeOnLine(4, {'key': '1001', 'name': 'Papeterie du Centre'}),
        ]);
        final brought = await files.stage(demoFirstSpaceId, file, requestId: 'demo-1');
        await files.check(demoFirstSpaceId, brought.batchId);
        final added = await files.apply(demoFirstSpaceId, brought.batchId);
        return added.state == TakeOnState.applied && added.counts.accepted == 1;
      } finally {
        container.dispose();
      }
    },
  ),
  WorkspaceFeature.dataReport: _state(_owner, 'the whole space as a printed report: every section holds the Demo\'s records', (_) => dataReportState()),
  // ── operations ───────────────────────────────────────────────────────
  WorkspaceFeature.workspaceStatus: _state(
    _owner,
    "the quarter's figures",
    (w) => w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.environmentPairs: _state(
    _owner,
    'the production side '
    'and its development twin',
    (w) => w.f.workspaces.workspaces.any((x) => x.environment == 'dev'),
  ),
  WorkspaceFeature.systemDate: _state(
    _owner,
    'the test side of the first business can be set to another date, which its owner may choose',
    (w) => w.f.workspaces.workspaces.any((x) => x.id == 'ws-1-dev' && x.environment == 'dev'),
  ),
  WorkspaceFeature.deployments: _state(
    _owner,
    'three deployments, one '
    'rolled back',
    (w) => w.f.deployments.journalRows.any((d) => d.rolledBackAt != null),
  ),
  // #3964 — the business's configuration travels in a file a second
  // business reads.
  WorkspaceFeature.configurationTransfer: _action(
    _owner,
    'Ada exports her business to a file and a second business reads it',
    (_) => configurationTransferJourney(),
  ),
  WorkspaceFeature.configurableSettings: _action(
    _owner,
    'Ada changes a setting for her business alone; it is refused out of '
    'bounds and on a guardrail',
    (_) => settingsJourney(),
  ),
  WorkspaceFeature.workspaceLibrary: _state(
    _owner,
    'templates to start '
    'from',
    (w) async => (await w.f.workspaces.fetchWorkspaceTemplates()).isNotEmpty,
  ),
  WorkspaceFeature.instanceWizard: _state(
    _owner,
    'the route of the instance wizard stays open where the flag is on and '
    'leaves where it is off',
    (_) => instanceWizardState(),
  ),
  // #2869 — the guide's demo setup states come with #2872.
  // #3963 — the guide's sample-data card holds the Demo's one batch and a fill
  // answers it: the Demo is itself sample data, so it loads no more.
  WorkspaceFeature.setupGuide: _state(
    _owner,
    'the setup guide holds done steps by its own records; its sample-data '
    'card holds the Demo\'s one batch, the Demo being sample data itself, and '
    'loads no more',
    (_) => setupGuideJourney(),
  ),
  WorkspaceFeature.decisionSurface: _state(
    _admin,
    'what needs a person, '
    'ranked',
    (w) =>
        w.f.events.events
            .where((e) => e.status == EventStatus.pending)
            .length >=
        3,
  ),
  WorkspaceFeature.workspaceOverview: _state(
    _owner,
    'what waits for Ada, then the figures she may read',
    (w) =>
        w.f.events.events.any((e) => e.status == EventStatus.pending) &&
        w.f.money.invoices.isNotEmpty,
  ),
  WorkspaceFeature.formHelpHints: _action(
    _member,
    'Bruno dismisses a hint and it stays dismissed; the hints come back',
    (_) => helpHintsJourney(),
  ),
  WorkspaceFeature.memberGettingStarted: _action(
    _member,
    'the Get started card points Bruno to choosing a time, then to his '
    'membership once he has booked',
    (_) => gettingStartedJourney(),
  ),
  WorkspaceFeature.placeFeedback: _action(
    _member,
    'Bruno rates his seat',
    (w) => w.bookings.any((r) => r.memberId == 'member-2'),
  ),
  WorkspaceFeature.taskRecorder: _action(
    _owner,
    'Ada records how she '
    'issues a bill',
    (w) => w.f.money.invoices.isNotEmpty,
  ),
  // A switch, kept: motion is how every screen moves, read once by the app
  // shell, and has no state or step to perform. Performable when a Demo
  // step shows a reduced-motion comparison.
  WorkspaceFeature.uiAnimations: _toggle('motion'),
  // #4006 — the owner opens the organisation's sheet and adds the Berlin
  // practice, the business of hers outside it, through the Demo's own
  // commands: it is a house afterwards.
  WorkspaceFeature.organisation: _action(
    _owner,
    'Ada adds the Berlin practice to her organisation',
    (w) async {
      final organisations = FakeOrganisationRepository.from(
        () => demoOrganisations(w.f.workspaces),
        businesses: () => demoBusinessesAsHouses(w.f.workspaces),
      );
      final before = (await organisations.myOrganisations()).single;
      if (before.houseOf(demoPracticeSpaceId) != null) return false;
      final refused = await organisations.add(before.id, demoPracticeSpaceId);
      final after = (await organisations.myOrganisations()).single;
      return refused == null && after.houseOf(demoPracticeSpaceId) != null;
    },
  ),
  // #4161 — the owner reads the shop stock: exact quantities, a syrup
  // received in thirds of a litre is 0.999999 l, and its movements.
  WorkspaceFeature.stockManagement: _action(
    _owner,
    'Ada reads the shop stock and finds the syrup received in thirds of a '
    'litre at exactly 0.999999 l',
    (w) async {
      final stock = DemoStockQueries(
        DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId)),
      );
      final onHand = await stock.onHandPage(demoFirstSpaceId);
      final moves = await stock.movementsPage(demoFirstSpaceId);
      return onHand.rows.any(
            (r) => r.itemName == 'Syrup' && r.quantity.text == '0.999999',
          ) &&
          moves.rows.isNotEmpty;
    },
  ),
  // #4169 — the owner tracks the T-shirt by expiry date with a shelf life; the
  // syrup, which has history, keeps the tracking its first movement fixed.
  WorkspaceFeature.stockLots: _action(
    _owner,
    'Ada tracks the T-shirt by expiry date with a shelf life of 30 days, and '
    'is told the syrup keeps the tracking its first movement fixed',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final shirt = (await config.item(demoFirstSpaceId, 'demo-item-shirt'))!;
      await config.saveItem(
        demoFirstSpaceId,
        StockItemConfig(
          itemId: shirt.itemId, revision: shirt.revision, stockable: shirt.stockable,
          purchasable: shirt.purchasable, sellable: shirt.sellable, inventoryUnit: shirt.inventoryUnit,
          tracking: 'expiry', shelfLifeDays: 30, units: shirt.units, codes: shirt.codes,
        ),
        'r-1',
      );
      final saved = (await config.item(demoFirstSpaceId, 'demo-item-shirt'))!;
      final syrup = (await config.item(demoFirstSpaceId, 'demo-item-syrup'))!;
      try {
        await config.saveItem(
          demoFirstSpaceId,
          StockItemConfig(
            itemId: syrup.itemId, revision: syrup.revision, stockable: true, purchasable: true,
            sellable: true, inventoryUnit: syrup.inventoryUnit, tracking: 'lot', shelfLifeDays: null,
            units: syrup.units, codes: syrup.codes,
          ),
          'r-2',
        );
        return false;
      } on StockConfigInUse {
        return saved.tracking == 'expiry' && saved.shelfLifeDays == 30;
      }
    },
  ),
  // #4171 — the delivery of the partly received order is put away into the
  // shop's stock, once: what arrived is put away, no more than arrived is.
  WorkspaceFeature.stockReceiving: _action(
    _owner,
    'Ada puts the 20 kg of coffee beans that arrived into the main store, '
    'and is told she cannot put away more than arrived',
    (w) async {
      final orders = FakePurchaseOrderRepository(
        suppliers: () => w.purchasing.suppliers.suppliers,
        services: () => w.f.money.services,
        now: () => w.now,
      );
      seedDemoPurchaseOrders(orders, w.now);
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final receiving = DemoStockReceivingCommands(demoFirstSpaceId, orders, config, ledger);
      final place = (await config.places(demoFirstSpaceId)).firstWhere((p) => p.code == 'MAIN').id;
      await receiving.putAway(demoFirstSpaceId, 'demo-receipt-3', [
        PutAwayAllocation(lineNo: 1, quantity: '20', locationId: place),
      ], 'req-1');
      try {
        await receiving.putAway(demoFirstSpaceId, 'demo-receipt-3', [
          PutAwayAllocation(lineNo: 1, quantity: '1', locationId: place),
        ], 'req-2');
        return false;
      } on StockConfigRefused catch (e) {
        final rows = await receiving.allocationsOfOrder(demoFirstSpaceId, 'demo-order-${w.now.year}-5');
        return e.reason == StockRefusal.overAllocated && rows.map((a) => a.enteredQuantity.text).toList().join() == '20';
      }
    },
  ),
  // #4170 — goods taken out of the stock, on the Demo's one ledger: a broken
  // mug is written off, and a take-out of more than is held moves nothing.
  WorkspaceFeature.stockTakeOut: _action(
    _owner,
    'Ada writes off a broken mug from the main store, and is told she cannot '
    'take out more mugs than the store holds',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final operations = DemoStockOperations(ledger, config: config, tags: DemoStockTags(), mayOpen: () => true);
      final main = (await config.places(demoFirstSpaceId)).firstWhere((p) => p.code == 'MAIN').id;
      await operations.takeOut(demoFirstSpaceId, StockTakeOutReason.loss, [
        StockLineDraft(itemId: 'demo-item-mugs', quantity: '1', fromLocationId: main),
      ], 'req-loss', loss: const StockLoss(cause: StockLossCause.damaged));
      try {
        await operations.takeOut(demoFirstSpaceId, StockTakeOutReason.loss, [
          StockLineDraft(itemId: 'demo-item-mugs', quantity: '500', fromLocationId: main),
        ], 'req-too-many', loss: const StockLoss(cause: StockLossCause.damaged));
        return false;
      } on StockNotEnough {
        return ledger.balance('demo-item-mugs', main).text == '35' && ledger.movements.first.reason == 'loss';
      }
    },
  ),
  // A gift set is packed from mugs and beans: how many can be packed follows the stock, and no set goes into itself.
  WorkspaceFeature.stockRecipes: _action(
    _owner,
    'Ada reads how many gift sets the mugs and beans are enough for, puts one more mug into each, '
    'and is told a set cannot be a component of itself',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final sets = DemoItemCompositions(ledger, config, () => const [], permissions: () => WorkspacePermission.values.toSet(), isOn: () => true);
      const set = DemoStockLedger.coffeeSetId;
      Future<ItemComposition> now() async => (await sets.compositions(demoFirstSpaceId, set)).single;
      CompositionPartDraft part(String item, String quantity, String unit) =>
          CompositionPartDraft(itemId: item, quantity: ExactQuantity.parse(quantity), unit: unit, wastePercent: ExactQuantity.zero);
      final two = await now();
      await sets.save(demoFirstSpaceId, itemId: set, variantId: null, expectedRevision: two.revision, requestId: 'req-three-mugs', parts: [
        part('demo-item-mugs', '3', 'piece'),
        part('demo-item-beans', '0.25', 'kg'),
      ]);
      final three = await now();
      try {
        await sets.save(demoFirstSpaceId, itemId: set, variantId: null, expectedRevision: three.revision, requestId: 'req-itself', parts: [
          part(set, '1', 'piece'),
        ]);
        return false;
      } on StockConfigRefused catch (e) {
        // the ledger holds 46 mugs, and beans for more sets than that
        return e.reason == StockRefusal.compositionInsideItself && two.enoughFor == 23 && three.enoughFor == 15;
      }
    },
  ),
  // #4294 — reorder points: two shop items are below theirs, the beans are ordered from their
  // preferred supplier as a draft (once per request), the syrup has no supplier chosen.
  WorkspaceFeature.stockReorder: _action(
    _owner,
    'Ada sees the beans and the syrup below their reorder point, makes a draft order of the beans '
    'from Torréfacteur du Midi, and the syrup stays "no supplier chosen"',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final reorder = DemoStockReorder(demoFirstSpaceId, ledger, config);
      final low = await reorder.low(demoFirstSpaceId);
      final list = await reorder.replenishment(demoFirstSpaceId);
      final group = list.groups.single;
      final draft = await reorder.createDraft(demoFirstSpaceId, supplierId: group.supplierId, lines: group.lines, requestId: 'req-draft');
      final again = await reorder.createDraft(demoFirstSpaceId, supplierId: group.supplierId, lines: group.lines, requestId: 'req-draft');
      return low.map((r) => r.itemId).toSet().containsAll({'demo-item-beans', 'demo-item-syrup'}) &&
          low.length == 2 &&
          group.supplierName == 'Torréfacteur du Midi' &&
          list.noSupplier.single.itemId == 'demo-item-syrup' &&
          draft.number != null &&
          again.number == draft.number;
    },
  ),
  // #4172 — goods go back: a part of a delivery returns to its supplier from
  // the place the goods are in, and more than the delivery held is refused.
  WorkspaceFeature.stockReturns: _action(
    _owner,
    'Ada returns 4 mugs of the delivery to the supplier, and is told she cannot '
    'return more than the delivery held',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final reversals = DemoStockReversals(ledger);
      await reversals.makeReturn(demoFirstSpaceId, 'return-1', StockReturnKind.supplier, const [
        (lineId: 'line-1', sourceMovementId: 'demo-stock-movement-3', quantity: '4', locationId: 'demo-place-main', note: '', again: null),
      ], 'req-1');
      try {
        await reversals.makeReturn(demoFirstSpaceId, 'return-2', StockReturnKind.supplier, const [
          (lineId: 'line-2', sourceMovementId: 'demo-stock-movement-3', quantity: '51', locationId: 'demo-place-main', note: '', again: null),
        ], 'req-2');
        return false;
      } on PostgrestException catch (e) {
        final allows = (await reversals.reversible(demoFirstSpaceId, ['demo-stock-movement-3']))['demo-stock-movement-3']!;
        return e.code == DkCode.dkg17 && ledger.balance('demo-item-mugs', 'demo-place-main').text == '32' && allows.remaining.text == '50';
      }
    },
  ),
  // #4172 — a count is approved before it moves the stock, and not if the
  // stock moved since.
  WorkspaceFeature.stockCounts: _action(
    _owner,
    'Ada counts 10 kg of beans where the ledger holds 12.5 and approves it, and '
    'a count the stock has moved since is refused',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final reversals = DemoStockReversals(ledger);
      await reversals.recordCount(demoFirstSpaceId, (countId: 'count-1', itemId: 'demo-item-beans', locationId: 'demo-place-main', observed: '10', requestId: 'req-1', variantId: null, lotId: null, reason: '', reasonCode: null));
      await reversals.decideCount(demoFirstSpaceId, 'count-1', StockCountDecision.apply, 'req-2');
      await reversals.recordCount(demoFirstSpaceId, (countId: 'count-2', itemId: 'demo-item-beans', locationId: 'demo-place-main', observed: '9', requestId: 'req-3', variantId: null, lotId: null, reason: '', reasonCode: null));
      await ledger.post(
        DemoStockPost(item: ledger.itemOf('demo-item-beans')!, quantity: ExactQuantity.parse('1'), from: 'demo-place-main', to: 'demo-place-shelf', reason: 'transfer'),
      );
      try {
        await reversals.decideCount(demoFirstSpaceId, 'count-2', StockCountDecision.apply, 'req-4');
        return false;
      } on PostgrestException catch (e) {
        return e.code == DkCode.dkg20 && ledger.balance('demo-item-beans', 'demo-place-main').text == '9';
      }
    },
  ),
  // #4435 — handling units: a pallet moves with its whole content through the ledger, a second move with the revision someone
  // else already used is refused and told where the unit is, an unpack leaves the content loose, a repack makes boxes of it, and a
  // code is unique.
  WorkspaceFeature.stockHandlingUnits: _action(
    _owner,
    'Ada moves the pallet of 30 mugs to Shelf A, a second move with the old revision is refused, and she repacks the carton of coffee into two boxes',
    (w) async {
      final ledger = DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId));
      final units = DemoStockHandlingUnits(ledger);
      final page = await units.page(demoFirstSpaceId);
      final pallet = page.rows.firstWhere((u) => u.code == 'PAL-001');
      final moved = await units.move(demoFirstSpaceId, 'req-1', unitId: pallet.id, toLocationId: 'demo-place-shelf', revision: pallet.revision);
      var refused = false;
      try {
        await units.move(demoFirstSpaceId, 'req-2', unitId: pallet.id, toLocationId: 'demo-place-main', revision: pallet.revision);
      } on StockUnitRefused catch (e) {
        refused = e.code == DkCode.dkg27;
      }
      final carton = (await units.page(demoFirstSpaceId)).rows.firstWhere((u) => u.code == 'CT-001');
      final boxes = await units.repack(
        demoFirstSpaceId,
        'req-3',
        sources: [RepackSource(unitId: carton.id, revision: carton.revision, line: const UnitLineDraft(itemId: 'demo-item-beans', quantity: '10'))],
        targets: [
          for (final n in [1, 2])
            UnitDraft(code: 'CT-001-$n', kind: HandlingUnitKind.box, locationId: carton.locationId, lines: const [UnitLineDraft(itemId: 'demo-item-beans', quantity: '5')]),
        ],
      );
      // the shelf held 12 mugs less the 2 the shop sold from it (#4173); the pallet brings 30
      return moved.locationId == 'demo-place-shelf' && ledger.balance('demo-item-mugs', 'demo-place-shelf').text == '40' && refused && boxes.length == 2;
    },
  ),
  // #4442 — units of measure: a business that sells cable by the metre and buys it by the km keeps a unit of its own (a drum of 50 m),
  // converts exactly through the metre, and a built-in unit keeps its factor; the installation cable received as 2 km is 2000 m in
  // stock, and the 25 m sold leave 1975 m.
  WorkspaceFeature.unitsOfMeasure: _action(
    _owner,
    'Ada adds a cable drum of 50 m, reads 2.5 km as 2500 m and 2 drums as 0.1 km, and the km keeps its factor when she tries another; '
    'the 2 km of installation cable received are 2000 m, and 1975 m are left after 25 m sold',
    (w) async {
      final units = DemoWorkspaceUnits();
      final drum = await units.save(
        demoFirstSpaceId,
        requestId: 'req-1',
        draft: const MeasureUnitDraft(code: 'drum', label: 'Cable drum', dimension: UnitDimension.length, factorNum: 50),
      );
      final all = await units.units(demoFirstSpaceId);
      final km = all.firstWhere((u) => u.code == 'km');
      final m = all.firstWhere((u) => u.code == 'm');
      final metres = convertUnit(ExactQuantity.parse('2.5'), km, m).value?.text == '2500';
      final kilometres = convertUnit(ExactQuantity.parse('2'), drum, km).value?.text == '0.1';
      var refused = false;
      try {
        await units.save(demoFirstSpaceId, requestId: 'req-2', draft: const MeasureUnitDraft(code: 'km', factorNum: 999));
      } on StockConfigRefused catch (e) {
        refused = e.reason == StockRefusal.registryUnit;
      }
      final ledger = DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId));
      final received = ledger.movements.firstWhere((m) => m.itemId == 'demo-item-cable' && m.reason == 'receipt');
      final cable = received.enteredQuantity.text == '2' && received.enteredUnit == 'km' && received.quantity.text == '2000' &&
          ledger.balance('demo-item-cable', 'demo-place-main').text == '1975';
      return metres && kilometres && refused && cable && all.length == 18; // the 13 built-ins, the 4 packaging units of the Demo, the drum
    },
  ),
  // #4512 — expense categories: the business keeps its own list; one added is offered, one retired is not, a name is kept once.
  WorkspaceFeature.expenseCategories: _action(
    _owner,
    'Ada adds Cleaning and retires Supplies: an expense is offered Cleaning and not Supplies, and a second Cleaning is refused',
    (w) async {
      final repo = InMemoryExpenseCategories();
      final cleaning = await repo.save(demoFirstSpaceId, label: 'Cleaning', requestId: 'req-1');
      final supplies = (await repo.categories(demoFirstSpaceId)).firstWhere((c) => c.code == 'supplies');
      await repo.setRetired(demoFirstSpaceId, supplies.id, retired: true, requestId: 'req-2');
      final offered = [for (final c in activeExpenseCategories(await repo.categories(demoFirstSpaceId))) c.code];
      var refused = false;
      try {
        await repo.save(demoFirstSpaceId, label: 'cleaning', requestId: 'req-3');
      } on PostgrestException catch (e) {
        refused = e.details == 'label_taken';
      }
      return offered.contains(cleaning.code) && !offered.contains('supplies') && refused;
    },
  ),
  // #4529 — service categories: the business keeps its own list; one added is offered, one retired is not, a name is kept once.
  WorkspaceFeature.serviceCategories: _action(
    _owner,
    'Ada adds Massages and Rooms and retires Rooms: a service is offered Massages and not Rooms, and a second Massages is refused',
    (w) async {
      final repo = InMemoryServiceCategories();
      final massages = await repo.save(demoFirstSpaceId, label: 'Massages', requestId: 'req-1');
      final rooms = await repo.save(demoFirstSpaceId, label: 'Rooms', requestId: 'req-2');
      await repo.setRetired(demoFirstSpaceId, rooms.id, retired: true, requestId: 'req-3');
      final offered = [for (final c in await repo.categories(demoFirstSpaceId)) if (!c.retired) c.id];
      var refused = false;
      try {
        await repo.save(demoFirstSpaceId, label: 'massages', requestId: 'req-4');
      } on PostgrestException catch (e) {
        refused = e.details == 'label_taken';
      }
      return offered.contains(massages.id) && !offered.contains(rooms.id) && refused;
    },
  ),
  // #3630 — classes and appointments: a service marked as a class, a room and a practitioner who gives it on her hours.
  // #4352 — and how she works here: an independent contractor linked to the business's own supplier, never an employee
  // of another business's member.
  WorkspaceFeature.sessions: _action(
    _owner,
    'Ada marks Yoga as a class for twelve, records Studio 1 and Ana, who gives Yoga on Mondays from 9:00 to 13:00; a second Studio 1 is refused, and Ana cannot give the coffee, which is no session; Ana is an independent contractor linked to the mats supplier, and making her an employee of a member of Studio Brighton is refused; her Monday class is given under that contract by itself, and naming an engagement of nobody for it is refused',
    (w) async {
      const yoga = ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12, delivery: ServiceDelivery.onSite);
      final engagements = InMemoryPractitionerEngagements(
        members: (_) => {'member-2'},
        suppliers: (_) => {'demo-supplier-mats': 'Bruno Kessler'},
      );
      final repo = InMemorySessionResources(
        offered: (ws, id) async => id == 'demo-yoga' && yoga.offered,
        engagements: engagements,
      );
      final room = await repo.saveRoom(demoFirstSpaceId, (name: 'Studio 1', kind: 'yoga', capacity: 12, place: null));
      final ana = await repo.savePractitioner(
        demoFirstSpaceId,
        const PractitionerDraft(displayName: 'Ana', serviceIds: {'demo-yoga'}, hours: [(weekday: 1, startMinute: 540, endMinute: 780)]),
      );
      var roomTaken = false;
      try {
        await repo.saveRoom(demoFirstSpaceId, (name: 'studio 1', kind: '', capacity: 1, place: null));
      } on PostgrestException catch (e) {
        roomTaken = e.details == 'name_taken';
      }
      var coffeeRefused = false;
      try {
        await repo.savePractitioner(demoFirstSpaceId, const PractitionerDraft(displayName: 'Ana', serviceIds: {'demo-coffee'}), id: ana);
      } on PostgrestException catch (e) {
        coffeeRefused = e.details == 'service_not_offered';
      }
      final kept = (await repo.practitioners(demoFirstSpaceId)).single;
      await repo.savePractitioner(
        demoFirstSpaceId,
        PractitionerDraft(
          displayName: 'Ana',
          serviceIds: const {'demo-yoga'},
          hours: kept.hours,
          engagements: EngagementChanges(added: [
            EngagementDraft(kind: EngagementKind.contractor, validFrom: DateTime(2026), supplierId: 'demo-supplier-mats'),
          ]),
        ),
        id: ana,
      );
      var elsewhereRefused = false;
      try {
        await repo.savePractitioner(
          demoFirstSpaceId,
          PractitionerDraft(
            displayName: 'Ana',
            serviceIds: const {'demo-yoga'},
            engagements: EngagementChanges(added: [
              EngagementDraft(kind: EngagementKind.employee, validFrom: DateTime(2026), memberId: 'brighton-teacher-dalia'),
            ]),
          ),
          id: ana,
        );
      } on PostgrestException catch (e) {
        elsewhereRefused = e.details == 'member_not_employee';
      }
      final engaged = await engagements.engagements(demoFirstSpaceId, ana);
      // her class takes the one engagement in force by itself; a choice must name one in force for it
      final sessions = InMemorySessionEngagements(
        engagements: engagements,
        now: () => DateTime(2026, 12, 2),
        sessions: {
          demoFirstSpaceId: [
            HeldSession(id: 'ana-yoga', practitionerId: ana, practitionerName: 'Ana', serviceId: 'demo-yoga',
                serviceName: 'Yoga', startsAt: DateTime(2026, 12, 7, 9)),
          ],
        },
      );
      final givenUnder = await sessions.engagementOf(demoFirstSpaceId, 'ana-yoga');
      var nobodysRefused = false;
      try {
        await sessions.choose(demoFirstSpaceId, 'ana-yoga', 'no-such-engagement', expectedRevision: 1);
      } on PostgrestException catch (e) {
        nobodysRefused = e.details == 'engagement_not_in_force';
      }
      return yoga.toRow()['offered_as'] == 'class' && room.capacity == 12 && roomTaken && coffeeRefused &&
          kept.serviceIds.contains('demo-yoga') && kept.hours.single.weekday == 1 && elsewhereRefused &&
          engaged.single.kind == EngagementKind.contractor && engaged.single.supplierName == 'Bruno Kessler' &&
          givenUnder == engaged.single.id && nobodysRefused && (await sessions.waiting(demoFirstSpaceId)).isEmpty;
    },
  ),
  // #3633 — passes and memberships: the studio's products; a change raises the revision, a change over another's is refused,
  // a second active product sold as the same till item is refused, and an archived product is kept.
  WorkspaceFeature.sessionPasses: _action(
    _owner,
    'Ada raises the ten-class pass to 130 €: a second change made from the old copy is refused; the trial cannot be sold '
        'as the item the pass is sold as; the old five-class pass stays archived',
    (w) async {
      final repo = InMemorySessionProducts(products: demoSessionProducts);
      final ten = (await repo.products(demoFirstSpaceId)).firstWhere((p) => p.id == 'demo-product-ten');
      final tenAtTill = await repo.saveProduct(demoFirstSpaceId,
          SessionProductDraft(kind: ten.kind, name: ten.name, sessions: 10, validityDays: 180, priceMinor: 13000,
              currency: 'EUR', catalogueItemId: 'demo-yoga'),
          id: ten.id, expectedRevision: ten.revision);
      var stale = false;
      try {
        await repo.saveProduct(demoFirstSpaceId, ten.draft, id: ten.id, expectedRevision: ten.revision);
      } on PostgrestException catch (e) {
        stale = e.code == sessionProductMovedCode;
      }
      final trial = (await repo.products(demoFirstSpaceId)).firstWhere((p) => p.id == 'demo-product-trial');
      var itemTaken = false;
      try {
        await repo.saveProduct(demoFirstSpaceId,
            SessionProductDraft(kind: trial.kind, name: trial.name, sessions: 1, validityDays: 30, priceMinor: 1500,
                currency: 'EUR', catalogueItemId: 'demo-yoga'),
            id: trial.id, expectedRevision: trial.revision);
      } on PostgrestException {
        itemTaken = true;
      }
      final all = await repo.products(demoFirstSpaceId);
      return tenAtTill.revision == 2 && tenAtTill.priceMinor == 13000 && stale && itemTaken &&
          all.where((p) => !p.active).single.id == 'demo-product-five-old';
    },
  ),
  // #3639 — session notices: Ada finds her bookings told in her account, each leading to its class, a place held for
  // her from the waiting list, a class called off and her five-class card ending soon, and turns her reminders off while
  // she keeps being told a booking is confirmed; the teacher of Yoga flow is told of her late cancellation, which opens
  // that class's people.
  WorkspaceFeature.sessionNotices: _action(
    _owner,
    'Ada reads in her account that her places in Yoga flow and in Pilates are booked, each entry naming the class and '
        'its time; she was told a place in Pilates was held for her from the waiting list, that the Barre class was '
        'called off with its class given back to her card, and that her five-class card ends in four days, which '
        'opens what she holds; she turns her class reminders off and keeps being told when a booking is confirmed. Chiara, who '
        'teaches Yoga flow, is told that a place in tomorrow\'s class was cancelled after its deadline, and may turn '
        'that notice off',
    (w) async {
      final told = w.f.events.events
          .where((e) => e.workspaceId == demoFirstSpaceId && e.type == EventType.sessionBooked)
          .toList();
      final choices = InMemorySessionNoticeChoices();
      final after = await choices.choose(demoFirstSpaceId, SessionNoticeKind.reminder, enabled: false);
      final late = w.f.events.events
          .where((e) => e.workspaceId == demoFirstSpaceId && e.type == EventType.sessionCancelledLate)
          .single;
      final teacher = await InMemorySessionNoticeChoices(teaches: true).choices(demoFirstSpaceId);
      final mine = w.f.events.events.where((e) => e.workspaceId == demoFirstSpaceId && e.subjectMemberId == 'member-1');
      final ending = mine.singleWhere((e) => e.type == EventType.sessionPassEnding);
      final calledOff = mine.singleWhere((e) => e.type == EventType.sessionCalledOff);
      return told.length == 2 &&
          mine.where((e) => e.type == EventType.sessionPlaceOffered).single.payload['session_id'] ==
              demoGivenClass &&
          calledOff.payload['session_id'] == demoCalledOffClass && calledOff.payload['paid_back'] == true &&
          ending.payload['entitlement_id'] == 'demo-held-five' && eventDestination(ending) == '/sessions/held' &&
          told.every((e) => e.subjectMemberId == 'member-1' && e.payloadStart != null) &&
          after.map((c) => '${c.raw}:${c.enabled}').join(',') == 'session_booked:true,session_reminder:false' &&
          late.subjectMemberId == 'member-3' &&
          eventDestination(late) == '/sessions/roster/${Uri.encodeComponent(demoLateClass)}' &&
          teacher.map((c) => c.kind).contains(SessionNoticeKind.cancelledLate);
    },
  ),
  // #3637 — appointments: Bruno books a massage in Léa's first free time of the next working day; Clara, asking for
  // the same time a moment later, is told it is taken and offered the next free times.
  WorkspaceFeature.sessionAppointments: _action(
    _member,
    'Bruno books a massage with Léa at her first free time of the next working day: it is held while he pays its deposit, '
        'a quarter of its price; Clara, asking for the same time a moment later, is told it is taken and offered the next '
        'free times',
    (w) async {
      final appointments = DemoAppointments(w.f.money, classBook(w.f.money.clock));
      var day = demoDateOf(w.f.money.clock()).add(const Duration(days: 1));
      if (day.weekday == DateTime.sunday) day = day.add(const Duration(days: 1));
      const lea = 'demo-practitioner-lea';
      final first = (await appointments.freeTimes(demoFirstSpaceId,
              serviceId: demoStudioMassageId, practitionerId: lea, day: day))
          .first;
      final booked = await appointments.book(demoFirstSpaceId,
          requestId: 'r-bruno', serviceId: demoStudioMassageId, practitionerId: lea, startsAt: first.startsAt,
          memberId: 'member-2');
      try {
        await appointments.book(demoFirstSpaceId,
            requestId: 'r-clara', serviceId: demoStudioMassageId, practitionerId: lea, startsAt: first.startsAt,
            memberId: 'member-3');
        return false;
      } on PostgrestException catch (e) {
        return booked.booking.state == SessionBookingState.held && booked.booking.deposit?.amountMinor == 1500 &&
            nextFreeTimesOf(e.details).isNotEmpty;
      }
    },
  ),
  // A room reserved: Ada keeps Studio Lumière for Inès on an afternoon to come; Inès finds the reservation in her week,
  // and a second one over it is refused naming what takes the room. Studio Brighton's own reservations have their test.
  WorkspaceFeature.sessionRoomReservations: _action(
    _owner,
    'Ada reserves the class room for Inès on an afternoon to come; Inès finds it in her week, a member who only sees '
        'the rooms reads that it is taken without for whom, and a second reservation over it is refused',
    (w) async {
      const room = 'demo-room-studio', ines = 'demo-practitioner-ines';
      final store = RoomReservationStore();
      InMemorySessionRoomReservations as(RoomCaller caller) => demoRoomReservations(
          caller: (_) => caller, now: w.f.money.clock, wall: (at) => at.toUtc(), store: store);
      final ada = as((manages: true, reserves: false, practitionerId: null));
      final day = demoDateOf(w.f.money.clock()).add(const Duration(days: 3));
      final from = demoAt(day.year, day.month, day.day, 14), to = demoAt(day.year, day.month, day.day, 16);
      RoomReserveRequest asked() => RoomReserveRequest(
          roomId: room, purpose: RoomPurpose.business, startsAt: from, endsAt: to, practitionerId: ines);
      await ada.reserve(demoFirstSpaceId, requestId: 'r-1', request: asked());
      final mine = await as((manages: false, reserves: true, practitionerId: ines))
          .holds(demoFirstSpaceId, from: from, to: to);
      final seen = await as((manages: false, reserves: false, practitionerId: null))
          .holds(demoFirstSpaceId, from: from, to: to);
      try {
        await ada.reserve(demoFirstSpaceId, requestId: 'r-2', request: asked());
        return false;
      } on PostgrestException catch (e) {
        return mine.single.mine && seen.single.details == null && '${e.details}'.contains('room_taken');
      }
    },
  ),
  // A room hired: Emil reads what three hours cost before he reserves them, and Ada, who sees the finances, reads the same
  // price in the reservation. The studio's invoice of last month's rooms has its journey.
  WorkspaceFeature.sessionRoomHire: _action(
    _owner,
    'Emil asks what three hours of the Treatment room cost, 54.00, and reserves them; Ada reads that price in his '
        'reservation, and somebody who only sees the rooms reads none',
    (w) async {
      final store = RoomReservationStore(), hired = demoStudioHire(w.f.money.clock());
      InMemorySessionRoomHire as(RoomCaller caller, {bool finance = false}) => demoRoomHire(
          caller: (_) => caller, now: w.f.money.clock, wall: (at) => at.toUtc(), store: store,
          hiredOut: (terms: (_) => demoHireRules('GBP', demoStudioZone), lines: (_) async => demoStudioRates,
              finance: (_) => finance, kept: hired, issue: null, bills: (_) => false));
      final emil = as((manages: false, reserves: true, practitionerId: 'demo-studio-emil'));
      final day = demoDateOf(w.f.money.clock()).add(const Duration(days: 3));
      final from = demoAt(day.year, day.month, day.day, 14), to = demoAt(day.year, day.month, day.day, 17);
      final quote = await emil.quote((workspaceId: demoStudioSpaceId, roomId: demoTreatmentRoomId, from: from, to: to,
          practitionerId: null, reservationId: null));
      final made = await emil.reserve(demoStudioSpaceId, requestId: 'r-1',
          request: RoomReserveRequest(roomId: demoTreatmentRoomId, purpose: RoomPurpose.ownWork, startsAt: from, endsAt: to));
      final read = await as((manages: true, reserves: false, practitionerId: null), finance: true)
          .record(demoStudioSpaceId, made.reservationId);
      try {
        await as((manages: false, reserves: false, practitionerId: null)).record(demoStudioSpaceId, made.reservationId);
        return false;
      } on PostgrestException {
        return quote is RoomHirePriced && quote.terms.amountMinor == 5400 && read.terms?.amountMinor == 5400;
      }
    },
  ),
  // The employees: two terms and one to come, somebody without an account, and nobody added up who has no amount.
  WorkspaceFeature.employees: _state(
    _owner,
    'Chiara is employed on her second terms, a third begin in two months; Elise has given no bank account; Ada, who '
        'manages the pay, reads both, and to whoever holds no right over pay the list is refused',
    (w) async {
      final now = w.f.money.clock();
      final today = demoDateOf(now);
      InMemoryEmploymentRepository as(EmploymentReach reach) =>
          demoEmployment(
            now: () => now,
            today: () => today,
            currencyOf: (_) => 'EUR',
            reach: (_) => reach,
            currency: 'EUR',
            longEmployed: demoStudioDaliaMemberId,
          );
      final all = await as(EmploymentReach.whole).all(demoFirstSpaceId);
      final chiara = all.singleWhere((e) => e.memberId == demoEmployee);
      final elise = all.singleWhere((e) => e.memberId == demoEmployeeWithoutAccount);
      try {
        await as(EmploymentReach.none).all(demoFirstSpaceId);
        return false;
      } on PostgrestException {
        return chiara.terms!.length == 3 && chiara.nextChange != null && chiara.accountGiven && !elise.accountGiven;
      }
    },
  ),
  // An absence asked for: when, never why.
  WorkspaceFeature.memberAbsences: _state(
    _owner,
    'Chiara asks for a morning off next week; the request waits for Ada and says when she will be away, not why',
    (w) => w.f.events.events.any((e) =>
        e.type == EventType.memberAbsence && e.status == EventStatus.pending && !e.payload.containsKey('kind')),
  ),
  // Freelance fees: who can earn one. A fee is stated for the business behind a freelance teacher, never for an employee.
  WorkspaceFeature.sessionFreelanceFees: _state(
    _owner,
    'Dalia gives the private lessons, Emil his massages and Priya the French as freelancers, each through a supplier a '
        'monthly statement is owed to; the classes Dalia gives as an employee name no supplier, so they earn no fee',
    (_) {
      final engagements = demoPractitionerEngagements[demoStudioSpaceId]!;
      final freelance = engagements.where((e) => e.kind == EngagementKind.contractor);
      return freelance.length == 3 && freelance.every((e) => e.supplierId != null) &&
          engagements.where((e) => e.kind == EngagementKind.employee).every((e) => e.supplierId == null);
    },
  ),
  // Classes on request: Advanced inversions (Dalia, Saturday, six places) is joined on request; one request was accepted,
  // one declined with a reason, one waits and one lapsed the Saturday before. Bruno asks to join, Ada accepts, and
  // Bruno's Me shows the class booked.
  WorkspaceFeature.sessionRequests: _action(
    _member,
    'Bruno asks to join Saturday\'s Advanced inversions with Dalia, a class of six places joined on request, and his '
        'request waits for the studio beside Tom\'s; Ada accepts it and Bruno\'s Me shows the class booked. Ellie\'s '
        'request was accepted, Priya\'s declined with a reason, and Sam\'s lapsed unanswered the Saturday before',
    (w) async {
      final book = classBook(w.f.money.clock);
      var me = 'member-2';
      var decides = false;
      final requests = DemoSessionJoinRequests(book, me: () => me, decides: () => decides, now: w.f.money.clock);
      final seeded = {for (final r in requests.all) r.person: r};
      const id = classOnRequestId;
      final sent = await requests.send(demoFirstSpaceId, requestId: 'r-bruno', sessionId: id, memberId: me,
          message: 'I hold a headstand.');
      final waits = (await requests.mine(demoFirstSpaceId)).single.waits;
      (me, decides) = ('member-1', true);
      final open = await requests.waiting(demoFirstSpaceId);
      final accepted = await requests.decide(demoFirstSpaceId, requestId: 'r-ada',
          joinRequestId: open.singleWhere((r) => r.memberId == 'member-2').id, accept: true);
      final mine = book.mineOf('member-2', workspaceId: demoFirstSpaceId, workspaceName: 'Atelier du Marché');
      final s = book.sessionOf(id)!;
      return s.join == SessionJoinMode.request && s.capacity == 6 && s.startsAt.weekday == DateTime.saturday &&
          seeded['Ellie Hughes']?.state == JoinRequestState.accepted &&
          (seeded['Priya Shah']?.reason ?? '').isNotEmpty && seeded['Tom Ellis']?.waits == true &&
          seeded['Sam Carter']?.state == JoinRequestState.lapsed &&
          sent.state == JoinRequestState.requested && waits && open.length == 2 &&
          accepted.outcome == JoinRequestOutcome.booked && s.taken == 2 &&
          mine.any((m) => m.sessionId == id && m.state == SessionBookingState.booked);
    },
  ),
  // #4620 — the main activity first: Ada puts the classes first for the members; the staff keep the calendar first.
  WorkspaceFeature.mainActivitiesOrder: _action(
    _owner,
    'Ada puts the classes first for the members: Bruno opens the app on the classes, then Reserve and the calendar; '
        'the staff still open it on the calendar, then Reserve; on his own phone Bruno puts the calendar first',
    (_) => mainActivitiesJourney(),
  ),
  // #4681 — promotional prices: the coffee picked on an invoice line and the gift basket at the counter, at their promotion.
  WorkspaceFeature.promotions: _action(
    _owner,
    'Ada has the coffee and the gift basket on promotion: an invoice line picks the coffee at 1.20 instead of 1.50, and the '
        'counter sells the basket at 34.00 instead of 39.00',
    (w) async {
      final coffee = DemoMoney().services.singleWhere((s) => s.id == 'service-coffee');
      final day = DateTime(2026, 12, 7);
      return coffee.priceOn(day, promotionsOn: true) == 120 &&
          coffee.priceOn(day, promotionsOn: false) == 150 &&
          demoTillPrice('demo-item-basket', const {}) == 3400;
    },
  ),
  // #4690, #4720 — renting out a space: one place of each kind rented to a billing customer by its own rate card.
  WorkspaceFeature.spaceRental: _action(
    _owner,
    'Ada rents to Atelier Lumi the First floor for a day, the Studio for a Saturday (the day price beats eight hours), '
        'the Team desk for three days and seat S1 for three hours; seat S2 takes the Team desk\'s prices',
    (w) async {
      final rentals = demoSpaceRentals(w.f, DemoSpaceKey.home);
      for (var i = 0; i < 10 && rentals.rentals.length < 4; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      final charged = {for (final r in rentals.rentals) r.place.kind: r.amountCents};
      final s2 = await rentals.quote(
        DemoSpaceKey.home.id,
        (kind: RentalPlaceKind.seat, id: DemoSpace.studioSeats.last),
        w.now,
        w.now.add(const Duration(hours: 30)),
      );
      return charged[RentalPlaceKind.level] == 60000 &&
          charged[RentalPlaceKind.office] == 16000 &&
          charged[RentalPlaceKind.desk] == 13500 &&
          charged[RentalPlaceKind.seat] == 1800 &&
          s2?.owner.id == DemoSpace.teamDesk;
    },
  ),
  // #4621 — the summary of the businesses Ada runs: one card each, in its own currency.
  WorkspaceFeature.businessesSummary: _action(
    _owner,
    'Ada opens on the summary of the businesses she runs: a card for each, Zurich in francs and Milan in euros, '
        'never added together',
    (w) async {
      final rows = await DemoBusinessesSummary(w.f).read();
      return rows.length >= 2 && {for (final r in rows) r.currency}.containsAll({'CHF', 'EUR'});
    },
  ),
  // #4532 — accounting export profiles: the DATEV numbers are kept per issuer; a second profile for the same issuer is refused.
  WorkspaceFeature.accountingExportProfiles: _action(
    _owner,
    'Ada keeps the DATEV numbers of the business: they are read again for the next export, and a second profile of the same issuer is refused',
    (w) async {
      final repo = InMemoryAccountingExportProfiles();
      const numbers = DatevProfileSettings(consultantNumber: '1234567', clientNumber: '12345');
      final made = await repo.save(demoFirstSpaceId, settings: numbers, requestId: 'req-1');
      final again = (await repo.profiles(demoFirstSpaceId)).single;
      var refused = false;
      try {
        await repo.save(demoFirstSpaceId, settings: numbers, requestId: 'req-2');
      } on PostgrestException catch (e) {
        refused = e.details == 'profile_taken';
      }
      return again.id == made.id && again.settings.clientNumber == '12345' && refused;
    },
  ),
  // #4534 — privacy records: the business's retention policies and data stores; a policy retired later stays on the store that names it.
  WorkspaceFeature.privacyRecords: _action(
    _owner,
    'Ada retires the policy her member files follow: the store keeps naming it, and a new store cannot name a retired policy',
    (w) async {
      final repo = InMemoryPrivacyRecords.starter();
      final members = (await repo.policies(demoFirstSpaceId)).firstWhere((p) => p.periodMonths == null);
      await repo.setPolicyRetired(demoFirstSpaceId, members.id, retired: true, requestId: 'req-1');
      final files = (await repo.stores(demoFirstSpaceId)).firstWhere((s) => s.policyId == members.id);
      var refused = false;
      try {
        await repo.saveStore(demoFirstSpaceId, name: 'Mailing list', purpose: 'News', policyId: members.id, requestId: 'req-2');
      } on PostgrestException catch (e) {
        refused = e.details == 'policy';
      }
      return files.policyId == members.id && refused;
    },
  ),
  // #4533 — VAT filing profiles: who files the returns of a country, dated; a newer row applies from its own day, the earlier one stays
  // for the quarter before, and a fiscal code that is no code is refused.
  WorkspaceFeature.vatFilingProfiles: _action(
    _owner,
    'Ada keeps who files the Italian returns from January, then a new declarant from April: each quarter files with its own, and a fiscal code that is no code is refused',
    (w) async {
      final repo = InMemoryVatFilingProfiles();
      VatFilerProfile from(DateTime day, String code) =>
          VatFilerProfile(validFrom: day, taxOffice: 'Milano 1', facts: {VatFilingFactKeys.declarantFiscalCode: code, VatFilingFactKeys.declarantRole: '1'});
      await repo.save(demoFirstSpaceId, countryCode: 'IT', facts: from(DateTime(2026), 'RSSMRA80A01H501U'), requestId: 'req-1');
      await repo.save(demoFirstSpaceId, countryCode: 'IT', facts: from(DateTime(2026, 4), 'VRDLGI70B02F205Z'), requestId: 'req-2');
      final rows = await repo.profiles(demoFirstSpaceId);
      final first = vatFilingProfileAt(rows, 'IT', DateTime(2026, 3, 31))?.facts.text(VatFilingFactKeys.declarantFiscalCode);
      final second = vatFilingProfileAt(rows, 'IT', DateTime(2026, 6, 30))?.facts.text(VatFilingFactKeys.declarantFiscalCode);
      var refused = false;
      try {
        await repo.save(demoFirstSpaceId, countryCode: 'IT', facts: from(DateTime(2026, 7), 'ABC'), requestId: 'req-3');
      } on PostgrestException catch (e) {
        refused = e.details == 'facts_malformed';
      }
      return first == 'RSSMRA80A01H501U' && second == 'VRDLGI70B02F205Z' && refused;
    },
  ),
  // #4518 — supplier contacts: a preferred purchasing contact, swapped by another; a malformed e-mail and a preferred one without e-mail are refused.
  WorkspaceFeature.supplierContacts: _action(
    _owner,
    'Ada gives a supplier two contacts and makes the second the preferred purchasing one: the first stops being preferred, and an address that is no address is refused',
    (w) async {
      final repo = InMemorySupplierContacts();
      final roles = await repo.roles(demoFirstSpaceId);
      final orders = roles.firstWhere((r) => r.code == 'orders').id;
      Future<void> add(String name, String email, {bool preferred = false}) => repo.saveContact(
        demoFirstSpaceId, SupplierContactDraft(supplierId: 's1', name: name, roleId: orders, email: email, preferred: preferred), requestId: 'r-$name');
      await add('Ana', 'ana@acme.test', preferred: true);
      await add('Bob', 'bob@acme.test', preferred: true);
      final contacts = await repo.contacts(demoFirstSpaceId, 's1');
      var refused = false;
      try {
        await add('Cy', 'not-an-address');
      } on PostgrestException catch (e) {
        refused = e.details == 'email_invalid';
      }
      return contacts.where((c) => c.preferred).map((c) => c.name).toList().join() == 'Bob' && refused;
    },
  ),
  // #4522 — payment-term profiles: one is the default and is never retired; a member asked for another is due after it once confirmed.
  WorkspaceFeature.paymentTermProfiles: _action(
    _owner,
    'Ada makes 45 days end of month the default, cannot retire it, and asks it for a member: once confirmed, an invoice of 15 January is due on 31 March',
    (w) async {
      final repo = InMemoryPaymentTermProfiles.starter(demoFirstSpaceId);
      final eom = (await repo.profiles(demoFirstSpaceId)).firstWhere((p) => p.code == 'p_45eom');
      await repo.save(demoFirstSpaceId, id: eom.id, draft: PaymentTermProfileDraft.of(eom).asDefault(), requestId: 'r-1');
      var refused = false;
      try {
        await repo.setRetired(demoFirstSpaceId, eom.id, retired: true, requestId: 'r-2');
      } on PostgrestException catch (e) {
        refused = e.details == 'default_retired';
      }
      repo.confirm(await repo.requestMemberProfile('m-2', profileId: eom.id));
      final defaults = (await repo.profiles(demoFirstSpaceId)).where((p) => p.isDefault).map((p) => p.id).toList();
      return refused && await repo.memberProfileId(demoFirstSpaceId, 'm-2') == eom.id && defaults.single == eom.id &&
          eom.dueOn(DateTime(2026, 1, 15)) == DateTime(2026, 3, 31);
    },
  ),
  // #4431 — the expiry report: what expired and what is about to, by date, the five basket pieces one by one, and a place keeps
  // its own.
  WorkspaceFeature.stockExpiryReport: _action(
    _owner,
    'Ada reads what expired and what expires in the next 30 days: the milk lot that expired comes first, the gift basket is listed piece by piece, and a place keeps only what it holds',
    (w) async {
      final expiry = DemoStockExpiry(() => DateTime(2026, 5, 13), DemoStockTags());
      final all = await expiry.report(demoFirstSpaceId, const ExpiryQuery());
      final first = all.rows.first;
      final pieces = all.rows.where((r) => r.isPiece).toList();
      final main = await expiry.report(demoFirstSpaceId, const ExpiryQuery(locationId: 'demo-place-main'));
      return first.lotCode == 'MILK-09' && first.days < 0 && pieces.length == 5 && pieces.every((p) => p.tag.isNotEmpty) && main.rows.every((r) => r.locationCode == 'MAIN');
    },
  ),
  // #4295 — the high-value shelf's plan made a task: counted blind (a counter is not told what the
  // ledger holds), a skip needs a reason, and every line counted or skipped completes the task.
  WorkspaceFeature.stockCycleCounts: _action(
    _owner,
    'Ada counts the high-value shelf blind, skips one line with a reason, and the task is complete',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final ledger = DemoStockLedger(demoFirstSpaceId, config);
      final reversals = DemoStockReversals(ledger);
      final cycle = DemoStockCycleCounts(
        demoFirstSpaceId,
        ledger,
        reversals,
        DemoStockRegistry(demoFirstSpaceId, ledger, config),
        DemoStockTags(),
        () => {WorkspacePermission.countStock},
        () => DateTime(2026, 5, 13),
      );
      final task = (await cycle.tasks(demoFirstSpaceId)).single;
      final lines = (await cycle.task(demoFirstSpaceId, task.taskId)).lines;
      if (lines.length < 2) return false;
      final blind = await cycle.countLine(demoFirstSpaceId, lines.first.lineId, '3', 'req-1');
      try {
        await cycle.skipLine(demoFirstSpaceId, lines[1].lineId, ' ', 'req-2');
        return false;
      } on PostgrestException catch (e) {
        if (e.code != DkCode.dkg07) return false;
      }
      for (final l in lines.skip(1)) {
        await cycle.skipLine(demoFirstSpaceId, l.lineId, 'Behind the pallet', 'skip-${l.lineId}');
      }
      final done = (await cycle.task(demoFirstSpaceId, task.taskId)).state == CountTaskState.complete;
      return blind.difference == null && blind.baseline == null && done && (await reversals.counts(demoFirstSpaceId)).length == 1;
    },
  ),
  // #4361 — the owner changes the shelf life of the drinks group: the preview says the milk follows, the syrup
  // keeps its own and the beans have their sub-group's; only the second save applies it, and the history says so.
  WorkspaceFeature.stockItemGroups: _action(
    _owner,
    'Ada changes the drinks group\'s shelf life, sees "applies to 1, 1 keeps its own", applies it and reads it in the history',
    (w) async {
      final groups = DemoItemGroups(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId), () => DateTime(2026, 5, 13));
      final drinks = (await groups.groups(demoFirstSpaceId)).firstWhere((g) => g.id == 'demo-group-drinks');
      final body = ItemGroupDraft(name: drinks.name, parentId: drinks.parentId, parameters: const {'shelf_life_days': 120});
      final preview = await groups.save(demoFirstSpaceId, requestId: 'preview', groupId: drinks.id, expectedRevision: drinks.revision, body: body, apply: false);
      final impact = preview.impact['shelf_life_days'];
      if (impact == null || impact.affected != 1 || impact.keptOwn != 1) return false;
      await groups.save(demoFirstSpaceId, requestId: 'apply', groupId: drinks.id, expectedRevision: drinks.revision, body: body);
      final milk = await groups.effective(demoFirstSpaceId, 'demo-item-milk');
      final history = await groups.history(demoFirstSpaceId, groupId: drinks.id);
      return milk.params['shelf_life_days']!.value == 120 && history.length == 1;
    },
  ),
  // #4359 — a scanner that types: the place goods are put into, then an item by its barcode and again by its
  // carton code, which counts the carton's exact twelve pieces.
  WorkspaceFeature.stockScanning: _action(
    _owner,
    'Ada scans the main store, then the mugs by their barcode and by their carton code (12 pieces)',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final resolver = DemoStockCodeResolver(demoFirstSpaceId, config, DemoStockRegistry(demoFirstSpaceId, DemoStockLedger(demoFirstSpaceId, config), config));
      final place = await resolver.resolve(demoFirstSpaceId, 'MAIN');
      final item = await resolver.resolve(demoFirstSpaceId, '4006381333931');
      final carton = await resolver.resolve(demoFirstSpaceId, 'MUG-CARTON');
      return place.kind == ScannedKind.place &&
          item.item?.id == 'demo-item-mugs' &&
          carton.unit?.factorNum == 12 &&
          (await resolver.resolve(demoFirstSpaceId, '9999999999')).kind == ScannedKind.unknown;
    },
  ),
  // #4363 — a tag read by the phone's NFC is bound to the shelf and then names it, and the same chip is
  // never bound twice to another owner.
  WorkspaceFeature.stockTags: _action(
    _owner,
    'Ada binds an NFC chip to a shelf; the scanner then reads that chip as the shelf and refuses it for another place',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final tags = DemoStockTags();
      final resolver = DemoStockCodeResolver(demoFirstSpaceId, config, DemoStockRegistry(demoFirstSpaceId, DemoStockLedger(demoFirstSpaceId, config), config), tags);
      await tags.bind(demoFirstSpaceId, requestId: 'r1', code: '04aa11bb', owner: const TagOwner.place('demo-place-back'));
      final read = await resolver.resolve(demoFirstSpaceId, '04AA11BB');
      try {
        await tags.bind(demoFirstSpaceId, requestId: 'r2', code: '04aa11bb', owner: const TagOwner.place('demo-place-shelf'));
        return false;
      } on StockTagRefused catch (e) {
        return read.kind == ScannedKind.tag && read.place?.id == 'demo-place-back' && e.code == DkCode.dkg22;
      }
    },
  ),
  // #4164 — the owner keeps a customer with no account: a business is added
  // to the head's billing customers and is listed beside the seeded ones.
  WorkspaceFeature.billingCustomers: _action(
    _owner,
    'Ada adds Studio Nord, a business with no account, to her billing '
    'customers, then invites Nordlicht GmbH to read its own invoices: the '
    'code is accepted and the customer is held apart from the members',
    (w) async {
      final stores = w.house(DemoSpaceKey.home).stores;
      final customers = stores.billingCustomers;
      final before = (await customers.fetch(demoFirstSpaceId)).length;
      await customers.create(
        demoFirstSpaceId,
        const BillingPartyDraft(company: 'Studio Nord', city: 'Kiel'),
        requestId: 'demo-scenario-studio-nord',
        capacity: 'business',
      );
      final after = await customers.fetch(demoFirstSpaceId);
      // #4164 B2 — the invitation, its acceptance and the customer's reads.
      final access = stores.billingAccess;
      final invitation = await access.invite(
        demoFirstSpaceId,
        'demo-customer-nordlicht',
        'scenario-1',
      );
      final preview = await access.preview(invitation.code);
      await access.accept(invitation.code);
      return before > 0 &&
          after.length == before + 1 &&
          after.any((c) => c.displayName == 'Studio Nord') &&
          preview.billedAs == 'Nordlicht GmbH' &&
          access.heldSubjects.containsAll({
            'demo-customer-weiss',
            'demo-customer-nordlicht',
          });
    },
  ),
  // #4166 — the owner sends a quote to a billing customer: the first send takes
  // the next reference from the quote series and freezes the revision.
  WorkspaceFeature.customerQuotes: _action(
    _owner,
    'Ada sends the draft quote to Hanna Weiss and it takes the next reference',
    (w) async {
      final quotes = w.house(DemoSpaceKey.home).stores.customerQuotes;
      final draft = (await quotes.quotes(demoFirstSpaceId)).firstWhere(
        (q) => q.status == QuoteStatus.draft && q.subjectId == 'demo-customer-weiss',
      );
      final rev = draft.draft!;
      final sent = await quotes.send(
        demoFirstSpaceId,
        draft.id,
        revision: rev.revision,
        version: rev.draftVersion,
      );
      final after = await quotes.quote(demoFirstSpaceId, draft.id);
      return sent.reference.startsWith('QUO-') &&
          after.status == QuoteStatus.sent &&
          after.current?.totals != null;
    },
  ),
  // #4623 — the owner confirms Hanna Weiss's draft order: the first
  // confirmation takes the next reference from the order series, freezes the
  // revision, and the telephone order of Monday stands confirmed beside it.
  WorkspaceFeature.salesOrders: _action(
    _owner,
    'Ada confirms the draft order of Hanna Weiss and it takes the next order number',
    (w) async {
      final orders = demoCustomerOrders(w.f, DemoSpaceKey.home);
      final all = (await orders.orders(demoFirstSpaceId)).orders;
      final draft = all.firstWhere((o) => o.status == OrderStatus.draft);
      final rev = draft.draft!;
      final done = await orders.confirm(demoFirstSpaceId, draft.id, revision: rev.revision, version: rev.draftVersion);
      final after = await orders.orderById(demoFirstSpaceId, draft.id);
      return all.any((o) => o.status == OrderStatus.confirmed && o.reference != null) &&
          done.reference.startsWith('ORD-') &&
          after.status == OrderStatus.confirmed &&
          after.current?.totals != null;
    },
  ),
  // The cleaning company is on another server and has opened the invitation; her yes makes the connection active, and the
  // coffee roaster there is connected already.
  WorkspaceFeature.businessesOnOtherServers: _action(
    _owner,
    'Ada looks at the business behind her cleaning company, on another server, and agrees to the connection',
    (w) async {
      final links = demoRemoteLinks(w.f, () => w.now);
      final before = await links.of(demoFirstSpaceId);
      // her customer Atelier Lumi, which has moved, waits as well, for another thing
      final waiting = before.waiting.singleWhere((l) => l.waitsForUs);
      await links.agree(waiting.id, waiting.toAgree.seen!);
      final after = await links.of(demoFirstSpaceId);
      return before.linkOf(demoConnectedSupplierId)!.isLive &&
          before.invitationOf(demoInvitedCustomerId) != null &&
          after.linkOf(demoWaitingSupplierId)!.state == RemoteLinkState.active &&
          after.waiting.map((l) => l.partyId).single == demoConnectedCustomerId;
    },
  ),
  // Kessler Conseil's quote for the mats reached the owner twice, 3,500.00 net and then 3,114.00; her yes makes the
  // order of the reference business, sent, and the quote accepted (the walk: demo_shared_order_journey_test).
  WorkspaceFeature.interWorkspaceOrders: _action(
    _owner,
    'Ada accepts the quote of Kessler Conseil, which came a second time for less, and has her purchase order',
    (w) async {
      final shared = demoCounterparts(w.f);
      final waiting = (await shared.of(demoFirstSpaceId))!.firstWhere((c) => c.origin == CounterpartKind.quote);
      final made = await shared.accept(demoFirstSpaceId, waiting.id, version: waiting.version, requestId: 'scenario');
      final order = w.f.stores.at(DemoSpaceKey.home).orders.orders.byId(made.documentId);
      return waiting.versions.length == 2 &&
          waiting.terms.netCents < waiting.versions.first.terms.netCents &&
          order?.state == PurchaseOrderState.sent;
    },
  ),
  // The owner sells to a customer met once: the order's first save makes the customer, marked one-time, which the
  // customer list leaves out while the order names it; the same request sent again makes no second one; kept, the
  // customer is listed.
  WorkspaceFeature.oneTimeCustomers: _action(
    _owner,
    'Ada writes an order for a passing customer, Jeanne Martin, and then keeps her as a customer',
    (w) async {
      final customers = w.house(DemoSpaceKey.home).stores.billingCustomers;
      final orders = demoCustomerOrders(w.f, DemoSpaceKey.home);
      const input = OrderDraftInput(
        subjectId: null,
        lines: [],
        oneTimeParty: BillingPartyDraft(firstName: 'Jeanne', lastName: 'Martin', city: 'Sète', countryCode: 'FR'),
        requestId: 'scenario-one-time',
      );
      final first = await orders.saveDraft(demoFirstSpaceId, input: input);
      final again = await orders.saveDraft(demoFirstSpaceId, input: input);
      final order = await orders.orderById(demoFirstSpaceId, first.orderId);
      final listed = await customers.fetch(demoFirstSpaceId);
      final made = (await customers.fetch(demoFirstSpaceId, includeOneTime: true))
          .where((c) => c.subjectId == order.subjectId)
          .single;
      await customers.keepOneTime(demoFirstSpaceId, made.subjectId);
      final kept = await customers.fetch(demoFirstSpaceId);
      return again.orderId == first.orderId &&
          made.oneTime &&
          made.draft.lastName == 'Martin' &&
          listed.every((c) => c.subjectId != made.subjectId) &&
          kept.any((c) => c.subjectId == made.subjectId && !c.oneTime);
    },
  ),
  // #4178 — the owner commits a service to a billing customer and starts it:
  // the engagement is ordered, then started, and nothing is invoiced by it.
  WorkspaceFeature.serviceFulfilment: _action(
    _owner,
    'Ada commits a coaching service to Hanna Weiss and starts it',
    (w) async {
      final house = w.house(DemoSpaceKey.home).stores;
      final customer = (await house.billingCustomers.fetch(demoFirstSpaceId)).first;
      final invoices = w.f.money.invoices.length;
      final opened = await demoServiceFulfilments(w.f, DemoSpaceKey.home).openDirect(
        demoFirstSpaceId,
        requestId: 'scenario-engagement',
        input: DirectEngagementInput(subjectId: customer.subjectId, description: 'Coaching', quantity: '3'),
      );
      final started = await demoServiceFulfilments(w.f, DemoSpaceKey.home).transition(
        demoFirstSpaceId,
        opened.fulfilment.id,
        expectedRevision: opened.fulfilment.revision,
        to: FulfilmentState.started,
        requestId: 'scenario-engagement-start',
      );
      return started.state == FulfilmentState.started && w.f.money.invoices.length == invoices;
    },
  ),
  // #3610 — Ctrl+K finds an invoice of the Demo by its number, and a
  // member by name.
  WorkspaceFeature.quickSearch: _action(
    _owner,
    'Ada presses Ctrl+K and finds an invoice by its number',
    (w) =>
        w.f.money.invoices.isNotEmpty && w.f.workspaces.workspaces.isNotEmpty,
  ),
  WorkspaceFeature.regionalFormats: _action(
    _member,
    'Bruno chooses Swiss formats and reads the business in them, its '
    'currency unchanged',
    (_) => regionalFormatsJourney(),
  ),
  WorkspaceFeature.navigationStyle: _action(
    _member,
    'Bruno chooses the menu over the bar, and choosing nothing brings the '
    'default back',
    (_) => navigationJourney(),
  ),
  // A switch, kept: the personal shell is the installation's answer (the
  // platform's defaults), not a business's state; performable when the Demo
  // holds its own installation defaults.
  WorkspaceFeature.personalShell: _toggle('Me as five destinations'),
  // #2833 — the installation's answer, on in the Demo: its businesses answer
  // a desk search with each outcome (demo_availability.dart).
  WorkspaceFeature.availabilitySearch: _state(
    _member,
    'a desk search over the directory: two quotes compared, a list price, '
    'an expired answer, one that does not answer',
    (w) async {
      final result = await searchAvailability(
        hosts: w.f.directory.cards,
        query: AvailabilityQuery(
          from: kTestNow,
          to: kTestNow.add(const Duration(hours: 8)),
          resource: 'desk',
          partySize: 1,
        ),
        ask: demoAvailabilityAsk(() => kTestNow),
        now: () => kTestNow,
      );
      final outcomes = {for (final h in result.hosts) h.outcome};
      return outcomes.containsAll({
            HostOutcome.available,
            HostOutcome.indicative,
            HostOutcome.expired,
            HostOutcome.unsupported,
          }) &&
          compareOffers(result.offers, kTestNow).groups.any(
            (g) => g.cheapest != null,
          );
    },
  ),
  WorkspaceFeature.memberAccountMenu: _state(
    _member,
    'a member sees "Account" instead of Settings, an owner and an admin do '
    'not',
    (_) => accountMenuJourney(),
  ),
  // #4009 — the mode is this demonstration itself, and what it shows first is
  // one organisation: the head and its houses in five countries and four
  // currencies, the Berlin practice outside it. Entered and reset by
  // demo_entry_test and demo_session_test.
  WorkspaceFeature.demoMode: _state(
    _owner,
    'the demonstration is one organisation: Atelier du Marché with its five '
    'houses in four currencies, and the Berlin practice outside it',
    (w) async {
      final organisation = (await demoOrganisations(w.f.workspaces)).single;
      return organisation.headWorkspaceId == demoFirstSpaceId &&
          {for (final h in organisation.houses) h.workspaceId}.containsAll(
            _organisation,
          ) &&
          {for (final h in organisation.houses) h.currencyCode}.length == 4 &&
          organisation.houseOf(demoPracticeSpaceId) == null;
    },
  ),
  // ── integrations ─────────────────────────────────────────────────────
  WorkspaceFeature.pushNotifications: _state(
    _owner,
    'the notices the business sends travel on the push channel; the Demo '
    'registers no device',
    (_) => pushLinesState(),
  ),
  // #3963 — the group link is stored and a member reads it.
  WorkspaceFeature.whatsappIntegration: _action(
    _owner,
    "Ada stores the space's group link and a member reads it",
    (_) => whatsappJourney(),
  ),
  WorkspaceFeature.einvoiceCustomerDelivery: _action(
    _owner,
    'a bill sent as an e-invoice through the configured channel, its receipt '
    'read, and the submission nobody could confirm settled',
    (_) => eInvoiceJourney(),
  ),
  // #3962 — an assistant connected in the reference business, the request it
  // left for confirmation, and the page's assistant that books a room.
  WorkspaceFeature.mcpAccess: _action(
    _owner,
    'Ada reads what her assistant may do and confirms the request it left',
    (_) => confirmRoomRequestJourney(),
  ),
  WorkspaceFeature.webMcp: _action(
    _owner,
    'the assistant in the page books the meeting room on a Thursday morning',
    (_) => webAssistantBooksJourney(),
  ),
  // #3960 — e-mail is recorded in the Demo's outbox; nothing is sent.
  WorkspaceFeature.reminderEmail: _action(
    _owner,
    'Ada e-mails the first reminder of an overdue bill; the customer '
    'without an address is refused',
    (_) => reminderEmailJourney(),
  ),
  WorkspaceFeature.invoiceEmail: _action(
    _owner,
    'Ada e-mails an invoice and sees it recorded with its date; the '
    'customer without an address is refused',
    (_) => invoiceEmailJourney(),
  ),
  // #4165 — a customer invoice without a member-month, drafted and issued.
  WorkspaceFeature.standaloneInvoicing: _action(
    _owner,
    'Ada invoices 1.5 hours at 80.00 to a customer with no booking behind it: '
    'the preview and the issued invoice state the exact quantity, and the same '
    'request never issues twice, and its customer declares it paid in one '
    'declaration apart from the monthly ones',
    (_) => standaloneInvoiceJourney(),
  ),
  WorkspaceFeature.projectTime: _action(
    _member,
    'Bruno records two hours on the open house and they wait; Ada declines them and says why, he corrects them, and '
    'once she accepts them they count. A place he booked becomes one event there, says when it is cancelled, and stays '
    'booked when the event goes',
    (_) async => await memberTimeJourney() && await bookedEventJourney(),
  ),
  // The plan of a project: nothing calculated is kept, so what waits for what decides the end each time it is read.
  WorkspaceFeature.projectSchedule: _action(
    _owner,
    'Ada plans a new meeting room: painted, carpeted, opened, the lamps beside the carpet. The plan says the day it opens '
    'and that the lamps have three days to spare; two more days of carpet open it two working days later, and taken back '
    'it opens as before',
    (_) => projectScheduleJourney(),
  ),
  // What a project delivers, by weight, and the price of a part that is done.
  WorkspaceFeature.projectMilestones: _action(
    _owner,
    'The open house is 20 % delivered; Ada achieves the first workshop, asked twice and done once: it is half delivered, '
    'the price of the workshop is ready to invoice and the day itself comes next; a change made on what stood before is '
    'refused',
    (_) => projectMilestonesJourney(),
  ),
  // #4561 — goods leave on a delivery of their own: the mugs invoice keeps eight to deliver after its first delivery.
  WorkspaceFeature.goodsDelivery: _action(
    _owner,
    'Ada invoiced twenty mugs and delivered twelve: the invoice took nothing out of the store at its issue and its '
    'delivery took twelve; nine more are refused, the last eight are delivered once, the same request answers the '
    'same delivery, and the invoice has nothing left to deliver',
    (_) => goodsDeliveryJourney(),
  ),
  // #4371 — France: the till journal, closed by month, kept as an archive that verifies with the public key alone.
  WorkspaceFeature.counterIscaFr: _action(
    _owner,
    'Ada closes last month of the French till journal: the counter opened, three sales, closed and its day close are '
    'chained and signed; the month closes once and not before it ended; its archive verifies with the business\'s '
    'public key alone, and one sale changed in it does not',
    (_) => tillJournalJourney(),
  ),
  // #4558 — a credit note of a goods invoice: one of three mugs credited and back in the store.
  WorkspaceFeature.invoiceCreditNotes: _action(
    _owner,
    'Ada sells three mugs on an invoice and credits one: the credit note cites the invoice and the line, the mug is back '
    'in the main store, the same request answers the same credit note, more than is left is refused, and the credited '
    'invoice can no longer be marked erroneous',
    (_) => creditNoteJourney(),
  ),
  // #4184 — a sale at the counter: rung up, priced by the server, paid in cash and numbered.
  WorkspaceFeature.counterReceipts: _action(
    _owner,
    'Ada rings up a litre of milk at the counter, takes the cash and the sale is numbered; then settles a lost card answer once, '
    'corrects a sale, gives money and goods back, each bounded by what it credits',
    (w) async => await tillSaleJourney() && await _counterBookJourney(w),
  ),
  // #4367 — the cash drawer: open with a float, sell, pay out, count and close.
  WorkspaceFeature.counterTillSessions: _action(
    _owner,
    'Ada opens the front counter with a 100.00 float, sells for cash, pays 5.00 out, counts the drawer and closes it, closes the day; a '
    'short count at the market stall closes only with its reason',
    (_) => tillDrawerJourney(),
  ),
  // #4373 — the till keeps selling for cash when the connection is lost, and the sales are sent when it returns.
  WorkspaceFeature.counterOfflineCash: _action(
    _owner,
    'the bakery sells three cash sales offline from the prices the till held, sends them in order when the connection returns '
    '(none twice), counts the drawer exactly and closes the day with them; a sale sent into the closed session is refused',
    (_) => tillOfflineJourney(),
  ),
  // #4448 — the owner lays out the bakery counter from the Bakery template with a calculator and publishes it.
  WorkspaceFeature.counterTillLayout: _action(
    _owner,
    'the owner starts the bakery counter from the Bakery template, adds a calculator beside the keypad, saves and publishes it; '
    'a save over a version that moved and an invalid layout are refused, and the same request answers the same version',
    (_) => tillLayoutJourney(),
  ),
  // #4368 — a cash sale's receipt printed with the drawer opened, its copy counted, a printer off refused.
  WorkspaceFeature.counterReceiptPrinter: _action(
    _owner,
    'a cash sale prints its receipt and opens the drawer; a second print is the copy the server counted, COPY 1, never a '
    'new receipt; a printer that cannot be reached is refused and the sale stays made; in a browser the next print is '
    'COPY 2, on the 58 mm roll the setting names',
    (_) => receiptPrinterJourney(),
  ),
  // #4514 — a reason of the business's own for paid-outs, offered for them only, and refused once archived.
  WorkspaceFeature.counterCashReasons: _action(
    _owner,
    'the owner adds a reason of the business for paid-outs; the till offers it for a paid-out and not for a paid-in and '
    'records a paid-out with it; archived, it is offered no more and a paid-out with it is refused',
    (_) => cashReasonsJourney(),
  ),
  // #4523 — the Demo's labels: the milk in its group's price tag with its GTIN as EAN-13, the mugs on a shelf label of
  // their own, and fifteen labels in 2 x 7 on two A4 pages.
  WorkspaceFeature.stockLabels: _action(
    _owner,
    "the milk prints in the drinks group's 58 mm price tag with its GTIN as EAN-13; the mugs keep a shelf label of their "
    'own, with their own code as Code 128; fifteen shelf labels in 2 x 7 take two A4 pages',
    (w) async {
      final config = DemoStockConfigCommands(demoFirstSpaceId);
      final groups = DemoItemGroups(demoFirstSpaceId, config, () => DateTime(2026, 5, 13));
      final labels = PortStockLabels(groups, config, (_) async => {'demo-item-milk': (name: 'Oat milk', priceCents: 249), 'demo-item-mugs': (name: 'Mugs', priceCents: 1200)});
      final read = await labels.items(demoFirstSpaceId, const ['demo-item-milk', 'demo-item-mugs']);
      final milk = read.firstWhere((f) => f.itemId == 'demo-item-milk');
      final mugs = read.firstWhere((f) => f.itemId == 'demo-item-mugs');
      return milk.format == 'tag_58' &&
          milk.barcode?.symbology == LabelSymbology.ean13 &&
          mugs.format == 'shelf_a4_2x7' &&
          mugs.barcode?.symbology == LabelSymbology.code128 &&
          shelfPagesOf(labelFormatOf('shelf_a4_2x7')!, 15) == 2;
    },
  ),
  // #4466 — the Demo's till board read by its typed code, a typo refused, its QR the same board.
  WorkspaceFeature.counterEmbeddedTerminal: _action(
    _owner,
    "the owner types the Demo till board's code and the ideaspark board is shown with its fingerprint; the same code with "
    'two symbols swapped is refused by its check, and the QR names the same board',
    (_) => tillBoardJourney(),
  ),
  // #4520 — the till keys of the items that show their stock say how many are in stock; the others say nothing more.
  WorkspaceFeature.counterStockOnKeys: _action(
    _owner,
    'the Mugs key at the till says how many mugs are in stock over the places that hold stock, and no other key carries a quantity',
    (_) async {
      const ws = demoFirstSpaceId;
      final config = DemoStockConfigCommands(ws);
      final ledger = DemoStockLedger(ws, config);
      final stock = await DemoTillStock(ledger, DemoItemGroups(ws, config, () => DateTime(2026, 11, 28))).stockOnKeys(ws);
      // #4812: over the places that hold stock -- the mugs on the road to the branch are on no shelf yet
      final places = await ledger.placeConfigs();
      var mugs = ExactQuantity.zero;
      for (final row in await ledger.onHand(itemId: 'demo-item-mugs')) {
        final place = places[row.locationId];
        if (place != null && (place.virtual || place.inTransit)) continue;
        mugs = mugs + row.quantity;
      }
      return stock.length == 2 && stock.containsKey('demo-item-coffee-set') && stock['demo-item-mugs'] == mugs.text;
    },
  ),
  // #4372 — the Demo shop sold two gift baskets by their tags and took one back by its tag: the other comes back by its
  // own tag, the one back already does not come back twice.
  WorkspaceFeature.counterTagSales: _action(
    _owner,
    'the owner takes back the second gift basket of the sale by its tag; the first, back already, is refused',
    (_) async {
      final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20)..seedGiftBaskets();
      final book = await till.book(demoFirstSpaceId);
      final sale = book.receipts.firstWhere((r) => r.lines.any((l) => l.pieces.length == 2));
      final tags = sale.lines.single.pieces;
      final number = await till.correct(demoFirstSpaceId, requestId: 'scenario-baskets', originalId: sale.id,
          lines: [CounterBookQuantity(lineId: sale.lines.single.id, quantity: '1')], reason: 'The second basket came back');
      // the correction this scenario made, by its number (the book's order is by time, #4873)
      final again = (await till.book(demoFirstSpaceId)).receipts.firstWhere((r) => r.number == number);
      var refused = false;
      try {
        await till.returnGoods(demoFirstSpaceId, requestId: 'scenario-baskets-twice', correctionId: again.id,
            lines: [CounterBookQuantity(lineId: again.lines.single.id, quantity: '1', pieces: [tags.first])]);
      } on Object catch (e) {
        refused = serverErrorCode(e) == DkCode.dkl08;
      }
      await till.returnGoods(demoFirstSpaceId, requestId: 'scenario-baskets-back', correctionId: again.id,
          lines: [CounterBookQuantity(lineId: again.lines.single.id, quantity: '1', pieces: [tags.last])]);
      return refused && (await till.book(demoFirstSpaceId)).byId(again.id)!.returned[again.lines.single.id] == '1';
    },
  ),
  // #4369 — the Leipzig house's till: its TSE is connected by the owner (the secrets kept, never shown again); its book
  // holds a mug signed by the TSE, its return signed too (#4611), and one sold while the TSE was out, final with its outage.
  WorkspaceFeature.counterTseDe: _action(
    _owner,
    'the owner connects the Leipzig house\'s TSE with its three secrets; the mug sold at its till is signed, its return '
    'is signed as the next transaction, and the one sold while the TSE was out is final with its outage and no number',
    (_) async {
      final connection = DemoTseConnection();
      final status = await connection.connect(demoSecondSpaceId, tssId: '9b1c4a52-1d7e-4f43-8f0a-3c2d1e0f9a87',
          environment: TseEnvironment.test, secrets: {for (final k in TseSecret.values) k.wire: 'demo-${k.wire}'});
      final till = seedDemoTseCounter(DemoTill(country: 'DE', currency: 'EUR', vatPercent: 19, tse: demoTseSignerFor('DE')));
      await pumpEventQueue();
      final receipts = (await till.book(demoSecondSpaceId)).receipts;
      final tse = [for (final r in receipts) (await till.receipt(demoSecondSpaceId, r.id)).tse];
      // the book lists the newest first: the outage, then the sale signed as transaction 1
      return status.complete && tse.length == 3 && tse.any((t) => t!.signed && t.number == 1) &&
          tse.any((t) => t!.signed && t.number == 2) && tse.any((t) => !t!.signed && t.number == null);
    },
    business: demoSecondSpaceId,
  ),
  // #4530 — the Demo shop's till categories: its items sit on Coffee, Fresh and Gifts; renamed, the mugs' chip is renamed.
  WorkspaceFeature.tillCategories: _action(
    _owner,
    'the owner renames Gifts to Presents and moves it first: the mugs keep their category and the till names their chip '
    'Presents, before Coffee; a second category named presents is refused',
    (_) async {
      final drawer = DemoTillDrawer();
      await drawer.saveTillCategory(demoFirstSpaceId, code: 'gifts', name: 'Presents', position: 5);
      final list = await drawer.tillCategories(demoFirstSpaceId);
      final mugs = (await DemoStockQueries(DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId))).items(demoFirstSpaceId))
          .firstWhere((i) => i.id == 'demo-item-mugs');
      var refused = false;
      try {
        await drawer.saveTillCategory(demoFirstSpaceId, name: 'presents');
      } on Object catch (e) {
        refused = serverErrorCode(e) == DkCode.dkl13;
      }
      return mugs.tillCategory == 'gifts' && list.first.code == 'gifts' && list.first.name == 'Presents' && refused;
    },
  ),
  // #4537 — a count of the beans that differs names its reason from the business's list; a reason of a changed price is not
  // one of a count's.
  WorkspaceFeature.stockCountReasons: _action(
    _owner,
    'the owner counts 9 kg of beans with the reason Counting error and the count keeps it; a count naming Goodwill, a '
    'reason of a changed price, is refused',
    (_) async {
      final ledger = DemoStockLedger(demoFirstSpaceId, DemoStockConfigCommands(demoFirstSpaceId));
      final reversals = DemoStockReversals(ledger);
      await reversals.recordCount(demoFirstSpaceId, (countId: 'count-r1', itemId: 'demo-item-beans', locationId: 'demo-place-main', observed: '9', requestId: 'req-r1', variantId: null, lotId: null, reason: 'shelf', reasonCode: 'counting_error'));
      var refused = false;
      try {
        await reversals.recordCount(demoFirstSpaceId, (countId: 'count-r2', itemId: 'demo-item-beans', locationId: 'demo-place-main', observed: '9', requestId: 'req-r2', variantId: null, lotId: null, reason: '', reasonCode: 'goodwill'));
      } on Object catch (e) {
        refused = serverErrorCode(e) == DkCode.dkl13;
      }
      final counts = await reversals.counts(demoFirstSpaceId);
      return counts.any((c) => c.countId == 'count-r1') && !counts.any((c) => c.countId == 'count-r2') && refused;
    },
  ),
  WorkspaceFeature.deliveryCharges: _action(
    _owner,
    'Ada adds the packing of the business to an order, and the order keeps it as a charge',
    (w) async {
      final container = ProviderContainer(overrides: demoOverrides(w.f))..listen(currentWorkspaceProvider, (_, _) {});
      try {
        // the space first: what it has switched on decides whether a charge may stand
        await container.read(currentWorkspaceProvider.future);
        final codes = await container.read(chargeCodesProvider(demoFirstSpaceId).future);
        final packing = codes.singleWhere((c) => !c.auto);
        final customer = (await container.read(billingCustomerRepositoryProvider).fetch(demoFirstSpaceId)).first;
        final charges = DocumentCharges()
          ..add(packing, amountText: '5', unit: flatRateLineUnit, unitName: 'flat rate');
        final orders = container.read(customerOrderRepositoryProvider);
        final saved = await orders.saveDraft(
          demoFirstSpaceId,
          input: OrderDraftInput(subjectId: customer.subjectId, orderedOn: demoDateOf(w.f.money.clock()), lines: charges.toLines('en', const {})),
        );
        charges.dispose();
        final line = (await orders.orderById(demoFirstSpaceId, saved.orderId)).draft!.lines.single;
        return line.charge?.code == packing.code && line.charge?.auto == false && line.unitPrice == '5';
      } finally {
        container.dispose();
      }
    },
  ),
  WorkspaceFeature.customerItemCodes: _action(
    _owner,
    'Ada stops using her customers\' own codes: the function is off, her customers and her stock stay',
    (w) async {
      Set<WorkspaceFeature> inForce() {
        final space = w.f.workspaces.workspaces.firstWhere((s) => s.id == demoFirstSpaceId);
        return effectiveFeatures(resolveEnabledFeatures(space.featureFlags), country: space.countryCode);
      }

      const needs = {WorkspaceFeature.billingCustomers, WorkspaceFeature.stockManagement};
      final before = inForce();
      final flags = w.f.workspaces.workspaces.firstWhere((s) => s.id == demoFirstSpaceId).featureFlags;
      await w.f.workspaces.setFeatureFlags(demoFirstSpaceId, {...Map<String, bool>.from(flags), 'customerItemCodes': false});
      final after = inForce();
      return before.containsAll({WorkspaceFeature.customerItemCodes, ...needs}) &&
          !after.contains(WorkspaceFeature.customerItemCodes) &&
          after.containsAll(needs);
    },
  ),
};

bool _open(_World w, String member) => w.f.money.invoices.any(
  (i) =>
      i.memberId == member &&
      i.totalCents > 0 &&
      (w.f.money.invoiceMatchesStore[i.id]?.paidCents ?? 0) < i.totalCents,
);

/// A member with charges this month and no bill for it yet.
bool _somethingToInvoice(_World w) {
  final month = '${w.now.year}-${w.now.month.toString().padLeft(2, '0')}';
  final billed = {
    for (final i in w.f.money.invoices)
      if (i.period == month && i.kind != InvoiceKind.settlement) i.memberId,
  };
  return w.f.money.ledger.any(
    (l) =>
        l.kind == LedgerKind.charge &&
        l.period == month &&
        !billed.contains(l.memberId),
  );
}

// #4735, #4758 — the person's own calendar, no feature since #4758 (always there): dates of several houses, and an invoice
// another business sent them.
final _meCalendarReads = _state(
    _owner,
    'Ada reads her own calendar: her bookings in several houses, and the invoice KC-2026-0003 that Kessler Conseil '
        'sent Lindner Beratung, which she reads through her grant, with its amount',
    (w) async {
      final items = await readMeCalendar(
        DemoMeCalendarRepository(w.f, w.f.stores.home.billingAccess),
        w.now.subtract(const Duration(days: 30)),
        w.now.add(const Duration(days: 30)),
      );
      final houses = {for (final i in items) if (i.member && i.kind == MeCalendarKind.booking) i.businessId};
      final received = items.where((i) => !i.member && i.number == 'KC-2026-0003').firstOrNull;
      return houses.length >= 2 &&
          received != null &&
          received.business == 'Kessler Conseil' &&
          received.amountMinor != null;
    },
  );

void main() {
  setUpAll(() => initializeDateFormatting('fr'));
  final world = _World(DemoFixture.build());

  test('every feature of the registry has a scenario, or a reason it '
      'cannot run without a server', () {
    final missing = [
      for (final f in WorkspaceFeature.values)
        if (!_scenarios.containsKey(f) && !demoFeaturesLeftOff.containsKey(f))
          f.name,
    ];
    expect(
      missing,
      isEmpty,
      reason:
          'give each a scenario in demo_scenarios_test.dart and the '
          'data that makes it true in lib/core/demo/seed/',
    );
    expect(
      [
        for (final f in _scenarios.keys)
          if (demoFeaturesLeftOff.containsKey(f) &&
              _scenarios[f]!.business == demoFirstSpaceId)
            f.name,
      ],
      isEmpty,
      reason:
          'a feature the head leaves off has no scenario in the head; one '
          'tied to a house is performed there, and the house has it on',
    );
    for (final f in _scenarios.keys.where(demoFeaturesLeftOff.containsKey)) {
      final house = world.f.workspaces.workspaces.firstWhere(
        (w) => w.id == _scenarios[f]!.business,
      );
      expect(
        effectiveFeatures(
          resolveEnabledFeatures(house.featureFlags),
          country: house.countryCode,
        ),
        contains(f),
        reason: '${f.name} is performed in ${house.id}, which must have it on',
      );
    }
  });

  test('the main space has every feature on but the ones left off, and '
      'every chain holds', () {
    final ws = world.f.workspaces.workspaces.firstWhere((w) => w.id == 'ws-1');
    final effective = effectiveFeatures(
      resolveEnabledFeatures(ws.featureFlags),
      country: ws.countryCode,
    );
    final expected = {
      for (final f in WorkspaceFeature.values)
        if (!demoFeaturesLeftOff.containsKey(f)) f,
    };
    expect(effective, expected);
  });

  test('every step of every process in the catalogue is covered', () {
    for (final process in workspaceProcesses) {
      for (final step in process.subprocesses) {
        for (final f in step.capabilities) {
          expect(
            _scenarios.containsKey(f) || demoFeaturesLeftOff.containsKey(f),
            isTrue,
            reason: '${process.key}/${step.key}/${f.name}',
          );
        }
      }
    }
  });

  test('every persona has something to do', () {
    final byPersona = {for (final s in _scenarios.values) s.persona};
    expect(byPersona, containsAll(DemoPersona.values));
  });

  test('a scenario outside the reference organisation is named in '
      '_elsewhere, and the list holds nothing stale', () {
    expect(_businessProblems(_scenarios, _elsewhere), isEmpty);
  });

  test('the guard bites: planted scenarios outside the reference business', () {
    final planted = {
      WorkspaceFeature.coOwner: _state(
        _owner,
        'planted',
        (_) => true,
      ),
      WorkspaceFeature.guestPasses: _action(
        _owner,
        'planted',
        (_) => true,
        business: demoLondonSpaceId,
      ),
      WorkspaceFeature.customFields: _action(
        _owner,
        'planted',
        (_) => true,
        business: demoPracticeSpaceId,
      ),
    };
    expect(_businessProblems(planted, const {}), [
      'guestPasses happens in $demoLondonSpaceId: name the reason',
      'customFields happens in $demoPracticeSpaceId, outside the organisation',
    ]);
    expect(
      _businessProblems(planted, {
        WorkspaceFeature.guestPasses: 'x',
        WorkspaceFeature.coOwner: 'stale',
      }),
      [
        'customFields happens in $demoPracticeSpaceId, outside the '
            'organisation',
        'coOwner is listed as elsewhere but happens in the head',
      ],
    );
  });

  test('the switch-only scenarios only fall', () {
    expect(
      _switchOnlyCount(_scenarios.values),
      _switchOnlyBudget,
      reason:
          'a feature takes a state or an action, not a switch; when one is '
          'upgraded, lower _switchOnlyBudget to the new count',
    );
  });

  test('a check reads the business its scenario names, and no other', () async {
    final inLondon = world.within(demoLondonSpaceId);
    expect(inLondon.house(DemoSpaceKey.london).key, DemoSpaceKey.london);
    expect(() => inLondon.house(DemoSpaceKey.newYork), throwsStateError);
    expect(() => inLondon.f, throwsStateError);
    expect(() => inLondon.bookings, throwsStateError);
    expect(() => world.house(DemoSpaceKey.london), throwsStateError);
    expect(world.house(DemoSpaceKey.home).key, DemoSpaceKey.home);
    // A planted scenario in London that reads the head, or New York, fails
    // when it runs; one that reads London passes.
    final reachesHead = _action(
      _owner,
      'planted',
      (w) => w.bookings.isNotEmpty,
      business: demoLondonSpaceId,
    );
    final reachesNewYork = _action(
      _owner,
      'planted',
      (w) => w.house(DemoSpaceKey.newYork).parts.money.invoices.isNotEmpty,
      business: demoLondonSpaceId,
    );
    final readsLondon = _action(
      _owner,
      'planted',
      (w) => w.house(DemoSpaceKey.london).parts.money.invoices.isNotEmpty,
      business: demoLondonSpaceId,
    );
    expect(
      () async => reachesHead.check(world.within(reachesHead.business)),
      throwsStateError,
    );
    expect(
      () async => reachesNewYork.check(world.within(reachesNewYork.business)),
      throwsStateError,
    );
    expect(await readsLondon.check(world.within(readsLondon.business)), isTrue);
  });

  test('#4758: the person reads their own calendar across houses (always there, no switch)', () async {
    expect(await _meCalendarReads.check(world.within(_meCalendarReads.business)), isTrue);
  });

  test('the budget bites: a planted extra switch is counted', () {
    final planted = [
      ..._scenarios.values,
      _toggle('planted'),
    ];
    expect(_switchOnlyCount(planted), isNot(_switchOnlyBudget));
  });

  group('the state each scenario starts from', () {
    for (final entry in _scenarios.entries) {
      final s = entry.value;
      if (s.kind == _Kind.toggle) continue;
      test('${entry.key.name} — ${s.persona.name}: ${s.story}', () async {
        expect(await s.check(world.within(s.business)), isTrue);
      });
    }
  });

  // #3031, #4819 -- Zurich's books read its licence billed in euros at its
  // recorded rate once approved: 480.00 EUR × 0.9383 = 450.38 CHF.
  test('the approved euro licence posts in francs at its rate', () async {
    final f = DemoFixture.build();
    final zurich = f.stores.at(DemoSpaceKey.zurich);
    await zurich.buying.purchases.decideBill(
      demoZurichSpaceId,
      'ch-bill-abroad',
      1,
      approve: true,
      reason: '',
      requestId: 'r-eur',
    );
    final profile = (await zurich.books.fetchBookProfiles(demoZurichSpaceId)).first;
    final set = await zurich.books.fetchPostings(
      demoZurichSpaceId,
      profile.issuerSiteId,
      f.seededAt.subtract(const Duration(days: 60)),
      f.seededAt,
    );
    final bill = set.postings.singleWhere(
      (p) => p.documentId == 'ch-bill-abroad' && p.kind == PostingKind.supplierBill,
    );
    expect(
      bill.lines.map((l) => (l.debit.currency, l.credit.minor)).toList(),
      [('CHF', 0), ('CHF', 45038)],
    );
  });
}
