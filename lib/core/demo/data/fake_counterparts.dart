// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The orders two linked businesses share, kept in memory by the server's rules: one answer per version, an older version
// is refused, the same acceptance asked twice makes one document, a line becomes an item once.
import 'dart:async' show FutureOr;

import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../trace/trace_logger.dart';
import 'demo_orders_domain.dart';

export 'demo_orders_domain.dart';

/// The businesses the customer or supplier of a document is linked with, the terms its sent revision shares, and which of
/// its lines are services.
typedef SharedDocument = ({Set<String> partners, int revision, CounterpartTerms terms, Set<String> services});

/// A link of a business as the setting asks for it: the other business, the side the open one has on it, and whether it
/// is confirmed.
typedef OwnLink = ({String partnerId, CounterpartSide side, bool confirmed});

/// The shared orders of the Demo and of the tests.
class FakeCounterpartRepository implements CounterpartRepository {
  /// [names] gives a business its name. [documentOf] reads a sent document for its proposal, null when it
  /// cannot be shared. [make] makes the document of the business that accepts; [makeItem] makes an item of
  /// a line. [mayRead] says whether the open person reads a side of a business, [mayAdd] whether they add items there.
  /// [stands] says whether two businesses are still linked.
  FakeCounterpartRepository({
    required this.names,
    required this.clock,
    required this.make,
    this.documentOf,
    this.makeItem,
    this.nameInOrder,
    this.mayRead,
    this.mayAdd,
    this.stands,
    this.linkOf,
    this.me,
  });

  final String Function(String workspaceId) names;
  final DateTime Function() clock;
  final Future<MadeCounterpart> Function(String workspaceId, Counterpart proposal, String requestId) make;
  final FutureOr<SharedDocument?> Function(String workspaceId, CounterpartKind kind, String documentId)? documentOf;
  final Future<String> Function(String workspaceId, Counterpart proposal, CounterpartLine line)? makeItem;

  /// Names the item in the line of the draft order it came from; what became of that line.
  final Future<AddedOrderLine> Function(String workspaceId, String orderId, CounterpartLine line, String itemId)?
  nameInOrder;
  final FutureOr<bool> Function(String workspaceId, CounterpartSide side)? mayRead;
  final FutureOr<bool> Function(String workspaceId)? mayAdd;
  final Future<bool> Function(({String seller, String buyer}) pair)? stands;

  /// Reads a link of a business's own by its id; null when it has none such.
  final FutureOr<OwnLink?> Function(String workspaceId, String linkId)? linkOf;

  /// The name of the open person, who switches a setting on in their own name.
  final FutureOr<String> Function(String workspaceId)? me;

  final List<_Shared> _rows = [];

  /// What takes over by itself, by the link it is switched on at, with the business and the link it belongs to.
  final Map<String, ({String workspaceId, OwnLink link, LinkAutoAccept setting})> _auto = {};

  /// The requests that were answered yes, in order; a test counts them.
  final List<String> accepted = [];

  /// Puts a proposal of [documentId] between two businesses, as its sender proposed it; its id.
  String seed({
    required ({String seller, String buyer}) between,
    required CounterpartKind kind,
    required String documentId,
    required CounterpartTerms terms,
    int revision = 1,
    Set<String> services = const {},
  }) {
    // the proposal to another business ends with what it read
    for (final other in _rows.where((r) => r.isOf(kind, documentId) && !r.isBetween(between))) {
      other.state = CounterpartState.ended;
    }
    final row = _rows.where((r) => r.isOf(kind, documentId) && r.isBetween(between)).firstOrNull;
    final version = CounterpartVersion(
      version: (row?.versions.length ?? 0) + 1,
      terms: terms,
      proposedAt: clock(),
      change: _change(row?.versions.last.terms, terms),
    );
    if (row != null) {
      row
        ..versions.add(version)
        ..revision = revision
        ..state = CounterpartState.proposed;
      return row.id;
    }
    final made = _Shared('counterpart-${_rows.length + 1}', between.seller, between.buyer, kind, services)
      ..documents[kind] = documentId
      ..revision = revision
      ..versions.add(version);
    _rows.add(made);
    return made.id;
  }

  /// The business that proposed [id], and its document.
  ({String businessId, String documentId}) senderOf(String id) {
    final row = _rows.firstWhere((r) => r.id == id);
    return (businessId: row.sender, documentId: row.documents[row.origin]!);
  }

  /// Ends the link of [id]: what was proposed cannot be answered any more, documents stay.
  void end(String id) => _rows.firstWhere((r) => r.id == id).state = CounterpartState.ended;

  @override
  Future<List<Counterpart>?> of(String workspaceId) async {
    await _endUnlinked();
    final adds = await _adds(workspaceId);
    return [
      for (final r in [..._rows.reversed])
        for (final side in CounterpartSide.values)
          if (r.businessOf(side) == workspaceId && (await mayRead?.call(workspaceId, side) ?? true))
            _seen(r, side, adds: adds),
    ];
  }

  /// Whether the open person makes items of lines in [workspaceId].
  Future<bool> _adds(String workspaceId) async => makeItem != null && (await mayAdd?.call(workspaceId) ?? true);

  /// Ends what stands between businesses whose link has ended.
  Future<void> _endUnlinked() async {
    for (final r in [..._rows]) {
      final linked = await stands?.call((seller: r.seller, buyer: r.buyer)) ?? true;
      if (!linked) r.state = CounterpartState.ended;
    }
  }

  /// The row [r] as the business on [side] reads it; [adds]: its person makes items.
  Counterpart _seen(_Shared r, CounterpartSide side, {required bool adds}) {
    final received = (side == CounterpartSide.seller) == (r.origin == CounterpartKind.purchaseOrder);
    final now = r.versions.last;
    final partnerId = r.businessOf(side == CounterpartSide.seller ? CounterpartSide.buyer : CounterpartSide.seller);
    final open = r.state == CounterpartState.proposed || r.state == CounterpartState.linked;
    return Counterpart(
      id: r.id,
      side: side,
      partnerId: received ? null : partnerId,
      partner: names(partnerId),
      origin: r.origin,
      received: received,
      state: r.state,
      version: now.version,
      revision: r.revision,
      terms: now.terms,
      proposedAt: now.proposedAt,
      accepted: r.documents.length > 1,
      automatic: received && r.automatic,
      canAnswer: received && r.state == CounterpartState.proposed,
      canAddItems: received && side == CounterpartSide.buyer && open && adds,
      reason: now.reason,
      documents: {
        for (final MapEntry(:key, :value) in r.documents.entries)
          if ((key == CounterpartKind.purchaseOrder) == (side == CounterpartSide.buyer)) key: value,
      },
      versions: [...r.versions],
      items: {
        if (received)
          for (final l in now.terms.lines)
            l.id: switch (r.items[l.id]) {
              final item? => (state: CounterpartLineItem.mapped, itemId: item),
              null when r.services.contains(l.id) => (state: CounterpartLineItem.service, itemId: null),
              null => (state: CounterpartLineItem.unmapped, itemId: null),
            },
      },
    );
  }

  @override
  Future<void> propose(
    String workspaceId,
    CounterpartKind kind,
    String documentId, {
    required String partnerId,
    required int revision,
    required String requestId,
  }) async {
    await _endUnlinked();
    final document = await documentOf?.call(workspaceId, kind, documentId);
    if (document == null || !document.partners.contains(partnerId)) throw _refused(DkCode.dkq22, 'no_link');
    if (document.revision != revision) throw _refused(DkCode.dkq20, 'stale');
    final buys = kind == CounterpartKind.purchaseOrder;
    final between = (seller: buys ? partnerId : workspaceId, buyer: buys ? workspaceId : partnerId);
    final rows = _rows.where((r) => r.isOf(kind, documentId));
    if (rows.any((r) => r.state == CounterpartState.linked)) throw _refused(DkCode.dkq20, 'answered');
    final row = rows.where((r) => r.isBetween(between)).firstOrNull;
    if (row != null && row.state == CounterpartState.proposed && row.revision == revision) return;
    final id = seed(
      between: between,
      kind: kind,
      documentId: documentId,
      terms: document.terms,
      revision: revision,
      services: document.services,
    );
    if (kind != CounterpartKind.quote) await _takeOver(_rows.firstWhere((r) => r.id == id));
  }

  /// Accepts [row] by itself where the business that received it has that switched on. What is refused waits for a person,
  /// and the business that sent it hears nothing of it. A quote never comes here: accepting it places an order.
  Future<void> _takeOver(_Shared row) async {
    final side = row.origin == CounterpartKind.purchaseOrder ? CounterpartSide.seller : CounterpartSide.buyer;
    final mine = row.businessOf(side);
    var on = false;
    for (final MapEntry(key: linkId, value: set) in _auto.entries.toList()) {
      if (set.workspaceId != mine || set.link.side != side || set.link.partnerId != row.sender) continue;
      // the setting ends with its link: a later link of the same two starts with it off
      if ((await linkOf?.call(mine, linkId))?.confirmed ?? false) on = true;
    }
    if (!on) return;
    try {
      await accept(mine, row.id, version: row.versions.last.version, requestId: '${row.id}:auto');
      row.automatic = true;
    } on Exception catch (e, st) {
      TraceLogger.instance.log(TraceLevel.debug, 'demo', 'linked order waits for a person', error: e, stackTrace: st);
    }
  }

  @override
  Future<LinkAutoAccept?> setAutoAccept(
    String workspaceId,
    String linkId, {
    required bool on,
    required String requestId,
  }) async {
    final link = await linkOf?.call(workspaceId, linkId);
    if (link == null) throw _refused(DkCode.dkq01, null);
    if (!on) {
      _auto.remove(linkId);
      return null;
    }
    if (!link.confirmed) throw _refused(DkCode.dkq22, 'no_link');
    final setting = _auto[linkId]?.setting ?? LinkAutoAccept(since: clock(), by: await me?.call(workspaceId) ?? '');
    _auto[linkId] = (workspaceId: workspaceId, link: link, setting: setting);
    return setting;
  }

  /// The orders kept here say nothing of how two documents stand, so there is no change to answer.
  @override
  Future<void> acceptChange(String workspaceId, CounterpartAsk ask, {required String requestId}) async =>
      throw _refused(DkCode.dkq01, null);

  /// As [acceptChange]: there is no change to refuse.
  @override
  Future<void> refuseChange(
    String workspaceId,
    CounterpartAsk ask, {
    required String reason,
    required String requestId,
  }) async => throw _refused(DkCode.dkq01, null);

  /// As [acceptChange]: no order here takes a wish.
  @override
  Future<void> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  }) async => throw _refused(DkCode.dkq01, null);

  /// As [acceptChange]: no two documents here differ.
  @override
  Future<void> takeTheirs(
    String workspaceId,
    String id, {
    required String digest,
    required String requestId,
  }) async => throw _refused(DkCode.dkq01, null);

  /// As [takeTheirs].
  @override
  Future<void> sendMine(String workspaceId, String id, {required String requestId}) async =>
      throw _refused(DkCode.dkq01, null);

  /// The setting of a link, for the list of a business's own links; null when it is off.
  LinkAutoAccept? autoAcceptOf(String linkId) => _auto[linkId]?.setting;

  @override
  Future<MadeCounterpart> accept(
    String workspaceId,
    String id, {
    required int version,
    required String requestId,
  }) async {
    final (row, seen) = await _received(workspaceId, id);
    final bought = row.origin == CounterpartKind.purchaseOrder;
    final kind = bought ? CounterpartKind.salesOrder : CounterpartKind.purchaseOrder;
    if (row.state == CounterpartState.linked && seen.version == version) {
      return (kind: kind, documentId: row.documents[kind]!);
    }
    _judge(row, seen, version);
    // a document its sender changed or withdrew since is not the one that was read
    final document = await documentOf?.call(row.sender, row.origin, row.documents[row.origin]!);
    if (documentOf != null && document?.revision != row.revision) throw _refused(DkCode.dkq20, 'stale');
    final made = await make(workspaceId, seen, requestId);
    accepted.add(requestId);
    row
      ..documents[made.kind] = made.documentId
      ..state = CounterpartState.linked;
    return made;
  }

  @override
  Future<void> refuse(
    String workspaceId,
    String id, {
    required int version,
    required String reason,
    required String requestId,
  }) async {
    final (row, seen) = await _received(workspaceId, id);
    if (row.state == CounterpartState.refused && row.answered == requestId) return;
    _judge(row, seen, version);
    final last = row.versions.removeLast();
    row
      ..versions.add(
        CounterpartVersion(
          version: last.version,
          terms: last.terms,
          proposedAt: last.proposedAt,
          reason: reason,
          change: last.change,
        ),
      )
      ..answered = requestId
      ..state = CounterpartState.refused;
  }

  @override
  Future<AddedItem> addItem(
    String workspaceId,
    String id,
    String lineId, {
    required int version,
    required String requestId,
  }) async {
    final (row, seen) = await _received(workspaceId, id);
    if (seen.version != version) throw _refused(DkCode.dkq20, 'stale');
    if (!seen.canAddItems) throw _refused(DkCode.dkq20, 'answered');
    if (row.services.contains(lineId)) throw _refused(DkCode.dkq21, 'service');
    final line = seen.terms.lines.firstWhere((l) => l.id == lineId);
    final item = row.items[lineId] ??= await makeItem!(workspaceId, seen, line);
    final order = row.documents[CounterpartKind.purchaseOrder];
    return (
      itemId: item,
      nextOrderFindsIt: line.articleCode.isNotEmpty,
      orderLine: switch (order) {
        null => AddedOrderLine.named,
        // an order made from a quote is sent at once
        _ when row.origin == CounterpartKind.quote => AddedOrderLine.asSent,
        final id => await nameInOrder?.call(workspaceId, id, line, item) ?? AddedOrderLine.changed,
      },
    );
  }

  /// The proposal [id] that [workspaceId] received, as it is kept and as it is read.
  Future<(_Shared, Counterpart)> _received(String workspaceId, String id) async {
    await _endUnlinked();
    final adds = await _adds(workspaceId);
    for (final r in _rows.where((r) => r.id == id)) {
      final side = r.origin == CounterpartKind.purchaseOrder ? CounterpartSide.seller : CounterpartSide.buyer;
      if (r.businessOf(side) == workspaceId) return (r, _seen(r, side, adds: adds));
    }
    throw _refused(DkCode.dkq01, null);
  }

  /// Refuses an answer to what was answered, ended or changed.
  void _judge(_Shared row, Counterpart seen, int version) {
    if (row.state == CounterpartState.ended) throw _refused(DkCode.dkq22, 'no_link');
    if (seen.version != version) throw _refused(DkCode.dkq20, 'stale');
    if (row.state != CounterpartState.proposed) throw _refused(DkCode.dkq20, 'answered');
  }

  /// What [now] changed against [before], as the server says it; null for a first version.
  CounterpartChange? _change(CounterpartTerms? before, CounterpartTerms now) {
    if (before == null) return null;
    final old = {for (final l in before.lines) l.id: _said(l)};
    final ids = {for (final l in now.lines) l.id};
    return (
      netCentsBefore: before.netCents,
      dates: before.validUntil != now.validUntil || before.wantedOn != now.wantedOn,
      added: [
        for (final l in now.lines)
          if (!old.containsKey(l.id)) l.id,
      ],
      removed: [
        for (final id in old.keys)
          if (!ids.contains(id)) id,
      ],
      changed: [
        for (final l in now.lines)
          if (old[l.id] case final was? when was != _said(l)) l.id,
      ],
    );
  }

  /// A refusal as the server words it.
  PostgrestException _refused(String code, String? detail) =>
      PostgrestException(message: 'a shared order was refused', code: code, details: detail);
}

/// Everything a line says, to tell two versions of it apart.
Object _said(CounterpartLine l) => (l.description, l.quantity, l.unit, l.unitPriceCents, l.articleCode);

/// One shared order as the server keeps it, read by both businesses.
class _Shared {
  _Shared(this.id, this.seller, this.buyer, this.origin, this.services);

  final String id;
  final String seller;
  final String buyer;
  final CounterpartKind origin;

  /// The lines that are services and need no item.
  final Set<String> services;
  final Map<CounterpartKind, String> documents = {};
  final Map<String, String> items = {};
  final List<CounterpartVersion> versions = [];
  int revision = 1;
  CounterpartState state = CounterpartState.proposed;

  /// Whether it was accepted by itself.
  bool automatic = false;

  /// The request that sent it back.
  String? answered;

  /// Whether it was made from the document [documentId] of [kind].
  bool isOf(CounterpartKind kind, String documentId) => origin == kind && documents[kind] == documentId;

  /// Whether it stands between these two businesses.
  bool isBetween(({String seller, String buyer}) pair) => seller == pair.seller && buyer == pair.buyer;

  /// The business that proposed it.
  String get sender => origin == CounterpartKind.purchaseOrder ? buyer : seller;

  /// The business on [side].
  String businessOf(CounterpartSide side) => side == CounterpartSide.seller ? seller : buyer;
}
