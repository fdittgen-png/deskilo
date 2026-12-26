// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The orders two linked businesses share, kept in memory by the server's rules: one answer per version, an older version
// is refused, the same acceptance asked twice makes one document, a line becomes an item once.
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../../features/money/domain/counterpart.dart';
import '../../codes/dk_code.dart';

/// The two businesses of a document and the terms its sent revision shares.
typedef SharedDocument = ({String seller, String buyer, int revision, CounterpartTerms terms});

/// The shared orders of the Demo and of the tests.
class FakeCounterpartRepository implements CounterpartRepository {
  /// [names] gives a business its name. [documentOf] reads a sent document for its proposal, null when its customer or
  /// supplier is no linked business. [make] makes the document of the business that accepts; [makeItem] makes an item of
  /// a line. [mayRead] says whether the open person reads a side of a business.
  FakeCounterpartRepository({
    required this.names,
    required this.clock,
    required this.make,
    this.documentOf,
    this.makeItem,
    this.mayRead,
  });

  final String Function(String workspaceId) names;
  final DateTime Function() clock;
  final Future<MadeCounterpart> Function(String workspaceId, Counterpart proposal, String requestId) make;
  final SharedDocument? Function(String workspaceId, CounterpartKind kind, String documentId)? documentOf;
  final Future<String> Function(String workspaceId, Counterpart proposal, CounterpartLine line)? makeItem;
  final bool Function(String workspaceId, CounterpartSide side)? mayRead;

  final List<_Shared> _rows = [];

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
    final row = _rows.where((r) => r.origin == kind && r.documents[kind] == documentId).firstOrNull;
    final version = CounterpartVersion(version: (row?.versions.length ?? 0) + 1, terms: terms, proposedAt: clock());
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

  /// Ends the link of [id]: what was proposed cannot be answered any more, documents stay.
  void end(String id) => _rows.firstWhere((r) => r.id == id).state = CounterpartState.ended;

  @override
  Future<List<Counterpart>?> of(String workspaceId) async => [
    for (final r in _rows.reversed)
      for (final side in CounterpartSide.values)
        if (r.businessOf(side) == workspaceId && (mayRead?.call(workspaceId, side) ?? true)) _seen(r, side),
  ];

  /// The row [r] as the business on [side] reads it.
  Counterpart _seen(_Shared r, CounterpartSide side) {
    final received = (side == CounterpartSide.seller) == (r.origin == CounterpartKind.purchaseOrder);
    final now = r.versions.last;
    final open = r.state == CounterpartState.proposed || r.state == CounterpartState.linked;
    return Counterpart(
      id: r.id,
      side: side,
      partner: names(r.businessOf(side == CounterpartSide.seller ? CounterpartSide.buyer : CounterpartSide.seller)),
      origin: r.origin,
      received: received,
      state: r.state,
      version: now.version,
      revision: r.revision,
      terms: now.terms,
      proposedAt: now.proposedAt,
      canAnswer: received && r.state == CounterpartState.proposed,
      canAddItems: received && side == CounterpartSide.buyer && open && makeItem != null,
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
    required int revision,
    required String requestId,
  }) async {
    final document = documentOf?.call(workspaceId, kind, documentId);
    if (document == null) throw _refused(DkCode.dkq18, 'no_link');
    if (document.revision != revision) throw _refused(DkCode.dkq20, 'stale');
    final row = _rows.where((r) => r.origin == kind && r.documents[kind] == documentId).firstOrNull;
    if (row?.state == CounterpartState.linked) throw _refused(DkCode.dkq20, 'answered');
    if (row != null && row.state == CounterpartState.proposed && row.revision == revision) return;
    seed(
      between: (seller: document.seller, buyer: document.buyer),
      kind: kind,
      documentId: documentId,
      terms: document.terms,
      revision: revision,
    );
  }

  @override
  Future<MadeCounterpart> accept(
    String workspaceId,
    String id, {
    required int version,
    required String requestId,
  }) async {
    final (row, seen) = _received(workspaceId, id);
    final bought = row.origin == CounterpartKind.purchaseOrder;
    final kind = bought ? CounterpartKind.salesOrder : CounterpartKind.purchaseOrder;
    if (row.state == CounterpartState.linked && seen.version == version) {
      return (kind: kind, documentId: row.documents[kind]!);
    }
    _judge(row, seen, version);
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
    final (row, seen) = _received(workspaceId, id);
    if (row.state == CounterpartState.refused && row.answered == requestId) return;
    _judge(row, seen, version);
    final last = row.versions.removeLast();
    row
      ..versions.add(
        CounterpartVersion(version: last.version, terms: last.terms, proposedAt: last.proposedAt, reason: reason),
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
    final (row, seen) = _received(workspaceId, id);
    if (seen.version != version) throw _refused(DkCode.dkq20, 'stale');
    if (!seen.canAddItems) throw _refused(DkCode.dkq20, 'answered');
    if (row.services.contains(lineId)) throw _refused(DkCode.dkq21, 'service');
    final line = seen.terms.lines.firstWhere((l) => l.id == lineId);
    final item = row.items[lineId] ??= await makeItem!(workspaceId, seen, line);
    return (itemId: item, nextOrderFindsIt: line.articleCode.isNotEmpty);
  }

  /// The proposal [id] that [workspaceId] received, as it is kept and as it is read.
  (_Shared, Counterpart) _received(String workspaceId, String id) {
    for (final r in _rows.where((r) => r.id == id)) {
      final side = r.origin == CounterpartKind.purchaseOrder ? CounterpartSide.seller : CounterpartSide.buyer;
      if (r.businessOf(side) == workspaceId) return (r, _seen(r, side));
    }
    throw _refused(DkCode.dkq01, null);
  }

  /// Refuses an answer to what was answered, ended or changed.
  void _judge(_Shared row, Counterpart seen, int version) {
    if (row.state == CounterpartState.ended) throw _refused(DkCode.dkq18, 'no_link');
    if (seen.version != version) throw _refused(DkCode.dkq20, 'stale');
    if (row.state != CounterpartState.proposed) throw _refused(DkCode.dkq20, 'answered');
  }

  /// A refusal as the server words it.
  PostgrestException _refused(String code, String? detail) =>
      PostgrestException(message: 'a shared order was refused', code: code, details: detail);
}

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

  /// The request that sent it back.
  String? answered;

  /// The business on [side].
  String businessOf(CounterpartSide side) => side == CounterpartSide.seller ? seller : buyer;
}
