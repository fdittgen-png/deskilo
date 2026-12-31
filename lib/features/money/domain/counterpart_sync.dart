// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the two documents of a shared order stand to each other once both businesses have theirs: what each states now,
// what one asks the other to change, and what was answered last.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'counterpart.dart';

/// Whether the two documents agree, and who has to answer while a change waits.
enum CounterpartSyncState {
  /// Both documents say the same.
  inSync('in_sync'),

  /// The seller has to answer.
  pendingSeller('pending_seller'),

  /// The buyer has to answer.
  pendingBuyer('pending_buyer'),

  /// The two differ and nothing waits.
  diverged('diverged'),

  /// A state of a newer server: nothing is offered.
  unknown('');

  const CounterpartSyncState(this.wire);

  /// The state in the server's word.
  final String wire;

  /// The state the server names [wire].
  static CounterpartSyncState of(String wire) => values.firstWhere((s) => s.wire == wire, orElse: () => unknown);
}

/// Why the two documents differ, or why a change could not be written.
enum CounterpartSyncReason {
  terms,
  price,
  currency,
  cancelled,
  received,
  billed,
  closed,
  sending,
  delivered,
  invoiced,

  /// A reason of a newer server: it is said without its cause, and nothing is offered.
  unknown;

  /// The reason the server names [wire]; null when it names none.
  static CounterpartSyncReason? of(String? wire) =>
      wire == null || wire.isEmpty ? null : values.asNameMap()[wire] ?? unknown;
}

/// How a business's own document of the order stands.
enum CounterpartDocumentState {
  /// There is no document yet.
  none,

  /// It is written and not confirmed or sent.
  draft,

  /// It is confirmed or sent.
  stands,
  cancelled,

  /// It stands, and a line of it has no price that can be handed over.
  unstated,

  /// A state of a newer server: nothing is offered.
  unknown;

  /// The state the server names [wire].
  static CounterpartDocumentState of(String wire) => values.asNameMap()[wire] ?? unknown;
}

/// What the document of one business states now.
@immutable
class CounterpartStatement {
  const CounterpartStatement({required this.state, this.digest = '', this.terms});

  /// Reads `mine` or `theirs`; null when the server sends none.
  static CounterpartStatement? of(JsonReader? r) {
    if (r == null) return null;
    return CounterpartStatement(
      state: CounterpartDocumentState.of(r.string('state')),
      digest: r.stringOr('digest'),
      terms: switch (r.objectOrNull('terms')) {
        null => null,
        final _ => CounterpartTerms.fromJson(r.raw('terms')),
      },
    );
  }

  final CounterpartDocumentState state;

  /// The mark of what was read, named when it is taken over; empty for the own document.
  final String digest;

  /// The terms; null for a draft and for a document that is not there.
  final CounterpartTerms? terms;
}

/// [terms] with each line under the id of the reader's own line it belongs to, to be compared with the reader's own.
CounterpartTerms counterpartOnOwnLines(CounterpartTerms terms) => CounterpartTerms(
  reference: terms.reference,
  currency: terms.currency,
  netCents: terms.netCents,
  wantedOn: terms.wantedOn,
  lines: [
    for (final l in terms.lines)
      CounterpartLine(
        id: l.match ?? l.id,
        description: l.description,
        quantity: l.quantity,
        unitPriceCents: l.unitPriceCents,
        unit: l.unit,
        unitCode: l.unitCode,
        articleCode: l.articleCode,
        priced: l.priced,
        priceWithVat: l.priceWithVat,
      ),
  ],
);

/// What [now] says otherwise than [was], line by line under the same ids. An article code alone is no difference: each
/// business has its own.
CounterpartChange counterpartDifference(CounterpartTerms was, CounterpartTerms now) {
  final old = {for (final l in was.lines) l.id: l}, current = {for (final l in now.lines) l.id};
  bool same(CounterpartLine a, CounterpartLine b) =>
      a.description == b.description &&
      a.quantity == b.quantity &&
      a.unit == b.unit &&
      (a.samePrice(b) || !a.priced || !b.priced);
  return (
    netCentsBefore: was.netCents,
    dates: was.wantedOn != now.wantedOn,
    added: [for (final l in now.lines) if (!old.containsKey(l.id)) l.id],
    removed: [for (final l in was.lines) if (!current.contains(l.id)) l.id],
    changed: [
      for (final l in now.lines)
        if (old[l.id] case final before? when !same(before, l)) l.id,
    ],
  );
}

/// What a change asks for.
enum CounterpartAskKind {
  revise,
  cancel,

  /// A kind of a newer server: nothing is offered.
  unknown;

  /// The kind the server names [wire].
  static CounterpartAskKind of(String wire) => values.asNameMap()[wire] ?? unknown;
}

/// A change of a joined order that waits for one of the two businesses.
@immutable
class CounterpartAsk {
  const CounterpartAsk({
    required this.id,
    required this.number,
    required this.side,
    required this.kind,
    required this.madeAt,
    this.reason = '',
    this.terms,
    this.agreedAt,
    this.automatic = false,
    this.weighed,
    this.canAnswer = false,
  });

  /// Reads one entry of a row's changes.
  factory CounterpartAsk.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 change');
    final kind = CounterpartAskKind.of(r.string('kind'));
    return CounterpartAsk(
      id: r.string('id'),
      number: r.integer('number'),
      side: r.string('side') == 'seller' ? CounterpartSide.seller : CounterpartSide.buyer,
      kind: kind,
      madeAt: r.dateTime('made_at'),
      reason: r.stringOr('reason'),
      terms: r.objectOrNull('terms') == null ? null : CounterpartTerms.fromJson(r.raw('terms')),
      agreedAt: r.dateTimeOrNull('agreed_at'),
      automatic: r.isTrue('automatic'),
      weighed: WeighedChange.of(r.objectOrNull('limits')),
      canAnswer: r.isTrue('can_answer') && kind != CounterpartAskKind.unknown,
    );
  }

  final String id;

  /// The change's number at the side that made it; an answer names it.
  final int number;

  /// The side that asks.
  final CounterpartSide side;
  final CounterpartAskKind kind;
  final DateTime madeAt;

  /// Why it is asked, as the other business typed it; empty for none.
  final String reason;

  /// The terms it asks for; null for a cancellation.
  final CounterpartTerms? terms;

  /// When the seller took it into a draft that nobody has confirmed yet; null while it was not answered.
  final DateTime? agreedAt;

  /// Whether the open business took it over by itself.
  final bool automatic;

  /// The limit it was weighed by, and why it asks; null where none was looked at.
  final WeighedChange? weighed;

  /// Whether the open business can answer it now.
  final bool canAnswer;
}

/// The last answer to a change of one side.
@immutable
class CounterpartAnswered {
  const CounterpartAnswered({
    required this.side,
    required this.kind,
    required this.applied,
    required this.answeredAt,
    this.reason = '',
    this.refusal,
    this.automatic = false,
    this.weighed,
  });

  /// Reads one entry of a row's answers.
  factory CounterpartAnswered.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 answered');
    return CounterpartAnswered(
      side: r.string('side') == 'seller' ? CounterpartSide.seller : CounterpartSide.buyer,
      kind: CounterpartAskKind.of(r.string('kind')),
      applied: r.stringOr('state') == 'applied',
      answeredAt: r.dateTimeOrNull('answered_at'),
      reason: r.stringOr('reason'),
      refusal: CounterpartSyncReason.of(r.stringOrNull('refusal')),
      automatic: r.isTrue('automatic'),
      weighed: WeighedChange.of(r.objectOrNull('limits')),
    );
  }

  /// The side whose change was answered.
  final CounterpartSide side;
  final CounterpartAskKind kind;

  /// Whether it came into the document; else it was refused.
  final bool applied;
  final DateTime? answeredAt;

  /// Why a person refused it; empty when none did.
  final String reason;

  /// Why the document could not take it; null when it could, or when a person refused it.
  final CounterpartSyncReason? refusal;

  /// Whether the open business took it over by itself.
  final bool automatic;

  /// The limit it was weighed by, and why it asks; null where none was looked at.
  final WeighedChange? weighed;
}

/// How a joined order stands, as one of its two businesses reads it.
@immutable
class CounterpartSync {
  const CounterpartSync({
    required this.state,
    required this.mine,
    this.reason,
    this.lineNo,
    this.bill = '',
    this.theirs,
    this.asks = const [],
    this.answered = const [],
  });

  /// Reads the part of a row of `counterparts_v1` that says how the two stand; null for a proposal that was not
  /// accepted, and on a server that does not compare the two.
  static CounterpartSync? of(JsonReader r) {
    final mine = CounterpartStatement.of(r.objectOrNull('mine'));
    if (mine == null) return null;
    final detail = JsonReader.of(r.objectOrEmpty('sync_detail'), context: 'counterparts_v1 detail');
    return CounterpartSync(
      state: CounterpartSyncState.of(r.stringOr('sync_state')),
      reason: CounterpartSyncReason.of(r.stringOrNull('sync_reason')),
      lineNo: detail.intOrNull('line'),
      bill: detail.stringOr('bill'),
      mine: mine,
      theirs: CounterpartStatement.of(r.objectOrNull('theirs')),
      asks: [for (final c in r.listOrAbsent('changes')) CounterpartAsk.fromJson(c)],
      answered: [for (final a in r.listOrAbsent('answered')) CounterpartAnswered.fromJson(a)],
    );
  }

  final CounterpartSyncState state;

  /// Why the two differ; null when they do not.
  final CounterpartSyncReason? reason;

  /// The line of the purchase order that holds a change back; null when none does, and at the seller.
  final int? lineNo;

  /// The bill that holds that line; empty for none.
  final String bill;
  final CounterpartStatement mine;

  /// What the other business's document states; null once the link ended, and while one of the two keeps no shared orders.
  final CounterpartStatement? theirs;

  /// What waits for an answer, at most one change of each side.
  final List<CounterpartAsk> asks;

  /// The last answer to each side's changes.
  final List<CounterpartAnswered> answered;

  /// The change the open business can answer; null when there is none.
  CounterpartAsk? get toAnswer => asks.where((a) => a.canAnswer).firstOrNull;

  /// Whether what the other business states can be taken into the own document. One that arrived, was closed, delivered
  /// or invoiced takes nothing in any more.
  bool get canTake =>
      _goes(theirs, mine) &&
      switch (reason) {
        CounterpartSyncReason.received ||
        CounterpartSyncReason.closed ||
        CounterpartSyncReason.delivered ||
        CounterpartSyncReason.invoiced => false,
        _ => true,
      };

  /// Whether what the own document states can be sent to the other business.
  bool get canSend => _goes(mine, theirs);

  /// Whether what [from] states can go into the document [to]: the two differ for a known reason and the link stands,
  /// [from] can be handed over, and [to] was not cancelled. Terms go into a document of the same currency only.
  bool _goes(CounterpartStatement? from, CounterpartStatement? to) =>
      state == CounterpartSyncState.diverged &&
      reason != CounterpartSyncReason.unknown &&
      to != null &&
      to.state != CounterpartDocumentState.cancelled &&
      switch (from?.state) {
        CounterpartDocumentState.cancelled => true,
        CounterpartDocumentState.stands => to.terms == null || from!.terms?.currency == to.terms?.currency,
        _ => false,
      };
}
