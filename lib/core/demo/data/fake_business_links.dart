// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two kinds of links as one relation, in memory: the Demo and the tests decide, read and write over a link with the
// server's rules. One decision confirms the opposite link too; what could not be made is said, and the decision stands.
import 'dart:async';

import 'package:deskilo/features/money/domain/billing_party_link.dart';
import 'package:deskilo/features/money/domain/business_link.dart';

/// A link as the opposite side needs it: who holds the record ([mine]), which business it names, and where it stands.
/// [asked] and [takenBack] are places in one order of events: the Demo's clock stands still within a session.
typedef FakeLinkRow = ({
  String id,
  String mine,
  String other,
  String recordId,
  BillingPartyLinkState state,
  int asked,
  int? takenBack,
  FakeAsker? askedBy,
});

/// Who asked for a link: their membership in the asking business, and whether they are an admin there.
typedef FakeAsker = ({String memberId, bool admin});

/// When links were asked, and when the business asked refused or ended them, as an order of events.
class FakeLinkOrder {
  static int _last = 0;

  final Map<String, int> _asked = {}, _takenBack = {};
  final Map<String, FakeAsker> _by = {};

  /// Notes that [linkId] was asked now, [by] whom.
  void ask(String linkId, FakeAsker? by) {
    _asked[linkId] = ++_last;
    if (by != null) _by[linkId] = by;
  }

  /// Who asked; null for a seeded link.
  FakeAsker? askerOf(String linkId) => _by[linkId];

  /// Notes that the business asked refused or ended [linkId] now.
  void takeBack(String linkId) => _takenBack[linkId] = ++_last;

  /// The place of the asking; a seeded link stood before everything.
  int askedAt(String linkId) => _asked[linkId] ?? 0;

  /// The place of the refusal or the end; null when there was none.
  int? takenBackAt(String linkId) => _takenBack[linkId];
}

/// Makes the opposite link of [linkId] for the business that decided it ([mine]) and says what became of it.
typedef FakeMirror =
    Future<MirrorOutcome> Function(String linkId, String mine, String other, MirrorChoice choice, {required bool again});

/// What each of the two in-memory link stores offers to the other one.
abstract interface class FakeLinkSide {
  /// Every link of the store that has an opposite (a teacher's has none), oldest first.
  Iterable<FakeLinkRow> get rows;

  /// Uses the waiting link of [recordId] to [other], or writes one: confirmed with [confirm], else asked with its notice.
  String putOpposite(String mine, String other, String recordId, String name, FakeAsker? by, {required bool confirm});

  /// The signed-in person as who asks for a link of [workspaceId].
  Future<FakeAsker?> askerIn(String workspaceId);

  /// Tells [asker] once that its link [linkId] of [subjectKind] was answered.
  Future<void> tellAnswer(String asker, FakeAsker? by, String linkId, String subjectKind, BillingPartyLinkState state);
}

/// Refuses a mirror no decision takes: one on a refusal, or of a teacher's link.
void checkMirror(MirrorChoice mirror, {required bool accept, bool hasOpposite = true}) {
  if (!mirror.isNone && !(accept && hasOpposite)) {
    throw const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.conflict);
  }
}

/// The suppliers or the billing customers of every business, as far as a link needs them.
class FakeLinkRecords {
  const FakeLinkRecords({required this.mayManage, required this.nameOf, required this.taxIds, required this.create});

  /// Whether the signed-in person manages these records in a business.
  final FutureOr<bool> Function(String workspaceId) mayManage;

  /// The name of a record of a business; null when it has none of that id.
  final String? Function(String workspaceId, String recordId) nameOf;

  /// The tax number of each record of a business that has one, by the record's id.
  final Map<String, String> Function(String workspaceId) taxIds;

  /// Makes the record a card describes; throws when it cannot be saved.
  final Future<String> Function(String workspaceId, BusinessCard card) create;

  /// The record of [workspaceId] with the tax number of [card], for whoever manages these records, if it is [free].
  Future<LinkMatch?> match(String workspaceId, BusinessCard card, bool Function(String recordId) free) async {
    final wanted = _plain(card.vatId);
    if (wanted.isEmpty || !await mayManage(workspaceId)) return null;
    for (final MapEntry(:key, :value) in taxIds(workspaceId).entries) {
      if (_plain(value) == wanted && free(key)) {
        return (id: key, name: nameOf(workspaceId, key) ?? '', business: card.legalName);
      }
    }
    return null;
  }

  /// A tax number without the signs people type into it.
  static String _plain(String vatId) => vatId.toUpperCase().replaceAll(RegExp(r'[ .\-]'), '');
}

/// What a confirmed link gives, and the making of its opposite.
class FakeBusinessLinkRepository implements BusinessLinkRepository {
  FakeBusinessLinkRepository({
    required this.customerLinks,
    required this.supplierLinks,
    required this.customers,
    required this.suppliers,
    required this.cardOf,
    required this.mayRead,
    required this.mayPurchase,
    required this.send,
    this.rentals = _noRentals,
  });

  /// The links of billing customers, and those of suppliers.
  final FakeLinkSide customerLinks, supplierLinks;

  /// The records those links are on.
  final FakeLinkRecords customers, suppliers;

  /// What a business states about itself.
  final BusinessCard Function(String workspaceId) cardOf;

  /// Whether the signed-in person may read the customers (or the suppliers) of a business.
  final FutureOr<bool> Function(String workspaceId, {required bool customer}) mayRead;

  /// Whether the signed-in person manages the purchases of a business.
  final FutureOr<bool> Function(String workspaceId) mayPurchase;

  /// Writes to the person who agreed to the link in a business; answers the conversation.
  final Future<String> Function(String workspaceId, String body) send;

  /// The bookings of a business in the name of one of its customers.
  final List<LinkedRental> Function(String workspaceId, String customerId) rentals;

  static List<LinkedRental> _noRentals(String _, String _) => const [];

  /// The opposite each link once made, by the link: once ended, it is not written a second time.
  final Map<String, String> _mirrored = {};

  /// The opposite of a customer's link: the asking business as a supplier of the one that decides.
  Future<MirrorOutcome> mirrorCustomer(String linkId, String mine, String other, MirrorChoice choice, {required bool again}) =>
      _mirror(customerLinks, supplierLinks, suppliers, linkId, mine, other, choice, again: again, oneTaxId: true);

  /// The opposite of a supplier's link: the asking business as a billing customer of the one that decides.
  Future<MirrorOutcome> mirrorSupplier(String linkId, String mine, String other, MirrorChoice choice, {required bool again}) =>
      _mirror(supplierLinks, customerLinks, customers, linkId, mine, other, choice, again: again, oneTaxId: false);

  /// The own supplier (or customer) that fits the asking business [other], unless it is linked to another one.
  Future<LinkMatch?> matchSupplier(String mine, String other) =>
      suppliers.match(mine, cardOf(other), (r) => !_elsewhere(supplierLinks, mine, other, r));

  /// The own billing customer that fits the asking business [other], unless it is linked to another one.
  Future<LinkMatch?> matchCustomer(String mine, String other) =>
      customers.match(mine, cardOf(other), (r) => !_elsewhere(customerLinks, mine, other, r));

  static bool _elsewhere(FakeLinkSide side, String mine, String other, String recordId) =>
      side.rows.any((l) => l.mine == mine && l.other != other && l.recordId == recordId && _isLive(l.state));

  Future<MirrorOutcome> _mirror(
    FakeLinkSide first,
    FakeLinkSide side,
    FakeLinkRecords records,
    String linkId,
    String mine,
    String other,
    MirrorChoice choice, {
    required bool again,
    required bool oneTaxId,
  }) async {
    if (choice.isNone) return MirrorOutcome.none;
    MirrorOutcome not(MirrorReason reason) => MirrorOutcome(MirrorState.notMade, reason: reason);
    if (!await records.mayManage(mine)) return not(MirrorReason.right);
    FakeLinkRow? live(BillingPartyLinkState state) =>
        side.rows.where((l) => l.mine == mine && l.other == other && l.state == state).firstOrNull;
    final confirmed = live(BillingPartyLinkState.confirmed);
    final standing = confirmed ?? live(BillingPartyLinkState.requested);
    var record = choice.wire;
    if (choice.isNew && standing != null || again && confirmed != null) {
      record = standing!.recordId;
    } else if (!choice.isNew && records.nameOf(mine, record) == null) {
      return not(MirrorReason.unknownRecord);
    }
    for (final l in side.rows) {
      if (l.mine == mine && l.other == other && l.recordId == record && l.state == BillingPartyLinkState.confirmed) {
        return MirrorOutcome(MirrorState.linked, linkId: l.id, recordId: record);
      }
    }
    final asking = first.rows.where((l) => l.id == linkId).firstOrNull;
    final asked = asking?.asked ?? 0;
    final takenBack = side.rows.any((l) => l.mine == mine && l.other == other && (l.takenBack ?? -1) > asked);
    final endedSince = side.rows.any((l) => l.id == _mirrored[linkId] && !_isLive(l.state));
    if (takenBack || endedSince) return not(MirrorReason.ended);
    if (_elsewhere(side, mine, other, record)) return not(MirrorReason.linkedElsewhere);
    final card = cardOf(other);
    final makes = choice.isNew && standing == null;
    if (makes) {
      if (oneTaxId && await records.match(mine, card, (_) => true) != null) return not(MirrorReason.taxIdTaken);
      record = await records.create(mine, card);
    }
    final confirm = asking?.askedBy?.admin ?? true;
    final name = records.nameOf(mine, record) ?? card.legalName;
    final opposite = side.putOpposite(mine, other, record, name, await side.askerIn(mine), confirm: confirm);
    _mirrored[linkId] = opposite;
    if (again && confirm) {
      await side.tellAnswer(other, asking?.askedBy, opposite, 'opposite', BillingPartyLinkState.confirmed);
    }
    final state = !confirm ? MirrorState.asked : (makes ? MirrorState.made : MirrorState.linked);
    return MirrorOutcome(state, linkId: opposite, recordId: record);
  }

  static bool _isLive(BillingPartyLinkState s) =>
      s == BillingPartyLinkState.requested || s == BillingPartyLinkState.confirmed;

  /// The confirmed link [linkId] on a record the person may read; anything else is the one refusal of an unknown link.
  Future<FakeLinkRow> _inUse(String linkId) async {
    for (final (side, customer) in [(customerLinks, true), (supplierLinks, false)]) {
      for (final l in side.rows) {
        if (l.id == linkId && l.state == BillingPartyLinkState.confirmed && await mayRead(l.mine, customer: customer)) {
          return l;
        }
      }
    }
    throw const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknown);
  }

  @override
  Future<BusinessCard> card(String linkId) async => cardOf((await _inUse(linkId)).other);

  @override
  Future<String> write(String linkId, String body) async => send((await _inUse(linkId)).other, body);

  @override
  Future<List<LinkedRentals>> rentalsOf(String workspaceId) async {
    if (!await mayPurchase(workspaceId)) {
      throw const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.notAllowed);
    }
    return [
      for (final l in customerLinks.rows)
        if (l.other == workspaceId && l.state == BillingPartyLinkState.confirmed)
          LinkedRentals(linkId: l.id, business: cardOf(l.mine).legalName, rentals: rentals(l.mine, l.recordId)),
    ];
  }
}
