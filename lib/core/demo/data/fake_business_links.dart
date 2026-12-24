// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two kinds of links as one relation, in memory: the Demo and the tests decide, read and write over a link with the
// server's rules. One decision confirms the opposite link too; what could not be made is said, and the decision stands.
// A code of another business makes a customer or a supplier with its name alone, and asks for the link.
import 'dart:async';

import 'package:deskilo/features/money/domain/billing_party_link.dart';

export 'package:deskilo/features/money/domain/billing_party_link.dart';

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

/// The answer to a link as the business that asked, [asker], is told it; [by] is the person who asked.
typedef FakeLinkAnswer = ({
  String asker,
  FakeAsker? by,
  String linkId,
  String subjectKind,
  BillingPartyLinkState state,
});

/// Makes the opposite link of [linkId] for the business that decided it ([mine]) and says what became of it.
typedef FakeMirror =
    Future<MirrorOutcome> Function(
      String linkId,
      String mine,
      String other,
      MirrorChoice choice, {
      required bool again,
    });

/// What each of the two in-memory link stores offers to the other one.
abstract interface class FakeLinkSide {
  /// Every link of the store that has an opposite (a teacher's has none), oldest first.
  Iterable<FakeLinkRow> get rows;

  /// Uses the waiting link of [recordId] to [other], or writes one: confirmed with [confirm], else
  /// asked with its notice.
  String putOpposite(String mine, String other, String recordId, String name, FakeAsker? by, {required bool confirm});

  /// The signed-in person as who asks for a link of [workspaceId].
  Future<FakeAsker?> askerIn(String workspaceId);

  /// Tells the business that asked its [answer], once.
  Future<void> tellAnswer(FakeLinkAnswer answer);

  /// The record whose link the request [requestId] of [mine] asked; null when it asked none.
  String? recordOfRequest(String mine, String requestId);

  /// Asks for the link of the record [recordId], called [name], with [code], as the record's own request does.
  Future<({String id, BillingPartyLinkState state})> askFor(
    String mine,
    String recordId,
    String name,
    String code,
    String requestId,
  );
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

/// The opposite direction of the link [linkId], which stands in [first]: written in [side] on one of [records] of the
/// business [mine] that decides, to the business [other] that asked. [oneTaxId]: a tax number stands on one record only.
typedef _Opposite = ({
  FakeLinkSide first,
  FakeLinkSide side,
  FakeLinkRecords records,
  String linkId,
  String mine,
  String other,
  bool oneTaxId,
});

/// What a confirmed link gives, the making of its opposite, and a new record from a code.
class FakeBusinessLinkRepository implements BusinessLinkRepository {
  FakeBusinessLinkRepository({
    required this.customerLinks,
    required this.supplierLinks,
    required this.customers,
    required this.suppliers,
    required this.cardOf,
    required this.businessOfCode,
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

  /// The business a typed code names, for a business that asks; null for every code that does not work. It uses nothing.
  final String? Function(String typed, String askingWorkspaceId) businessOfCode;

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
  Future<MirrorOutcome> mirrorCustomer(
    String linkId,
    String mine,
    String other,
    MirrorChoice choice, {
    required bool again,
  }) => _mirror((
    first: customerLinks,
    side: supplierLinks,
    records: suppliers,
    linkId: linkId,
    mine: mine,
    other: other,
    oneTaxId: true,
  ), choice, again: again);

  /// The opposite of a supplier's link: the asking business as a billing customer of the one that decides.
  Future<MirrorOutcome> mirrorSupplier(
    String linkId,
    String mine,
    String other,
    MirrorChoice choice, {
    required bool again,
  }) => _mirror((
    first: supplierLinks,
    side: customerLinks,
    records: customers,
    linkId: linkId,
    mine: mine,
    other: other,
    oneTaxId: false,
  ), choice, again: again);

  /// The own supplier (or customer) that fits the asking business [other], unless it is linked to another one.
  Future<LinkMatch?> matchSupplier(String mine, String other) =>
      suppliers.match(mine, cardOf(other), (r) => !_elsewhere(supplierLinks, mine, other, r));

  /// The own billing customer that fits the asking business [other], unless it is linked to another one.
  Future<LinkMatch?> matchCustomer(String mine, String other) =>
      customers.match(mine, cardOf(other), (r) => !_elsewhere(customerLinks, mine, other, r));

  /// Whether a record of [mine] has a live link to a business that is not [other].
  static bool _elsewhere(FakeLinkSide side, String mine, String other, String recordId) =>
      side.rows.any((l) => l.mine == mine && l.other != other && l.recordId == recordId && _isLive(l.state));

  static MirrorOutcome _not(MirrorReason reason) => MirrorOutcome(MirrorState.notMade, reason: reason);

  /// The links that already stand in the opposite direction, whatever their state.
  static Iterable<FakeLinkRow> _standing(_Opposite o) =>
      o.side.rows.where((l) => l.mine == o.mine && l.other == o.other);

  /// Writes the opposite link [choice] asks for, or says why it is not made; the decision itself stands either way.
  Future<MirrorOutcome> _mirror(_Opposite o, MirrorChoice choice, {required bool again}) async {
    if (choice.isNone) return MirrorOutcome.none;
    if (!await o.records.mayManage(o.mine)) return _not(MirrorReason.right);
    final record = _recordOf(o, choice, again: again);
    if (record == null && !choice.isNew) return _not(MirrorReason.unknownRecord);
    final done = _standing(o)
        .where((l) => l.recordId == record && l.state == BillingPartyLinkState.confirmed)
        .firstOrNull;
    if (done != null) return MirrorOutcome(MirrorState.linked, linkId: done.id, recordId: done.recordId);
    final asking = o.first.rows.where((l) => l.id == o.linkId).firstOrNull;
    if (_endedSince(o, asking?.asked ?? 0)) return _not(MirrorReason.ended);
    if (record != null && _elsewhere(o.side, o.mine, o.other, record)) return _not(MirrorReason.linkedElsewhere);
    final agreed = agrees(asking?.askedBy);
    if (record == null && agreed && o.oneTaxId && await o.records.match(o.mine, cardOf(o.other), (_) => true) != null) {
      return _not(MirrorReason.taxIdTaken);
    }
    return _put(o, record, asking?.askedBy, again: again);
  }

  /// The record the opposite link is on: the one of a link that already stands, else the chosen one. Null when a new
  /// record is to be made, and when the chosen one is unknown.
  static String? _recordOf(_Opposite o, MirrorChoice choice, {required bool again}) {
    String? at(BillingPartyLinkState state) => _standing(o).where((l) => l.state == state).firstOrNull?.recordId;
    final confirmed = at(BillingPartyLinkState.confirmed);
    if (again && confirmed != null) return confirmed;
    if (choice.isNew) return confirmed ?? at(BillingPartyLinkState.requested);
    return o.records.nameOf(o.mine, choice.wire) == null ? null : choice.wire;
  }

  /// Whether the agreement of the business that asked no longer holds: it refused or ended an opposite link after it
  /// asked, or the opposite this link once made has ended.
  bool _endedSince(_Opposite o, int asked) =>
      _standing(o).any((l) => (l.takenBack ?? -1) > asked) ||
      o.side.rows.any((l) => l.id == _mirrored[o.linkId] && !_isLive(l.state));

  /// Whether [by], who asked for a link, agrees for the asking business by asking: only an admin does.
  static bool agrees(FakeAsker? by) => by?.admin ?? true;

  /// Writes the opposite link on [record], or on a new one. When [by], who asked, does not agree for the asking business,
  /// the link waits for that business, and a new record has its name alone.
  Future<MirrorOutcome> _put(_Opposite o, String? record, FakeAsker? by, {required bool again}) async {
    final confirm = agrees(by);
    final card = confirm ? cardOf(o.other) : _nameOnly(cardOf(o.other));
    final on = record ?? await o.records.create(o.mine, card);
    final name = o.records.nameOf(o.mine, on) ?? card.legalName;
    final id = o.side.putOpposite(o.mine, o.other, on, name, await o.side.askerIn(o.mine), confirm: confirm);
    _mirrored[o.linkId] = id;
    if (again && confirm) {
      const state = BillingPartyLinkState.confirmed;
      await o.side.tellAnswer((asker: o.other, by: by, linkId: id, subjectKind: 'opposite', state: state));
    }
    final made = record == null ? MirrorState.made : MirrorState.linked;
    return MirrorOutcome(confirm ? made : MirrorState.asked, linkId: id, recordId: on);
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

  @override
  Future<NewLinkedRecord> newRecord(String workspaceId, NewLinkedRecordKind kind, String code, String requestId) async {
    final (side, records) = switch (kind) {
      NewLinkedRecordKind.customer => (customerLinks, customers),
      NewLinkedRecordKind.supplier => (supplierLinks, suppliers),
    };
    if (!await records.mayManage(workspaceId)) {
      throw const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.notAllowed);
    }
    NewLinkedRecord answer(String recordId, String linkId, BillingPartyLinkState state, {required bool replayed}) =>
        NewLinkedRecord(
          recordId: recordId,
          linkId: linkId,
          state: state,
          name: records.nameOf(workspaceId, recordId) ?? '',
          replayed: replayed,
        );
    var record = side.recordOfRequest(workspaceId, requestId);
    final again = record != null;
    if (record == null) {
      final other = businessOfCode(code, workspaceId);
      if (other == null) throw const BillingPartyLinkRefusal(BillingPartyLinkRefusalKind.unknownBusiness);
      final live = side.rows.where((l) => l.mine == workspaceId && l.other == other && _isLive(l.state));
      final standing = live.where((l) => l.state == BillingPartyLinkState.confirmed).firstOrNull ?? live.firstOrNull;
      // answered here: the request of a record would use the code up
      if (standing != null) return answer(standing.recordId, standing.id, standing.state, replayed: true);
      record = await records.create(workspaceId, _nameOnly(cardOf(other)));
    }
    final link = await side.askFor(workspaceId, record, records.nameOf(workspaceId, record) ?? '', code, requestId);
    return answer(record, link.id, link.state, replayed: again);
  }

  /// What is known of a business before it confirms a link: its name.
  static BusinessCard _nameOnly(BusinessCard card) => BusinessCard(
    legalName: card.legalName,
    street: '',
    postalCode: '',
    city: '',
    countryCode: '',
    vatId: '',
    legalId: '',
    currency: card.currency,
    chargesVat: false,
  );
}
