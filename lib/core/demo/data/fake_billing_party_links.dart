// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the in-memory links of billing customers to the businesses they
// are: the Demo and the widget tests read this, with the server's rules of
// 1048 and 1059 (a code that names no business that can be asked -- unknown,
// used, expired, revoked or the seller's own -- is refused one way, a replay
// answers the same link, only an admin of the business asked decides, either
// side ends a link, only an admin makes or revokes a code).
import 'dart:async';


import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';

import '../demo_table.dart';
import 'fake_business_links.dart';

/// The links of billing customers, in memory.
class FakeBillingPartyLinkRepository implements BillingPartyLinkRepository, FakeLinkSide {
  FakeBillingPartyLinkRepository({
    required this.businesses,
    FutureOr<bool> Function(String workspaceId)? mayManage,
    FutureOr<bool> Function(String workspaceId)? isAdminOf,
    this.onRequested,
    this.onEnded,
    DateTime Function()? clock,
  }) : mayManage = mayManage ?? _always,
       isAdminOf = isAdminOf ?? _always,
       _clock = clock ?? DateTime.now;

  static FutureOr<bool> _always(String _) => true;

  /// The businesses that exist, by id, with their names.
  final Map<String, String> businesses;

  /// Whether the signed-in person manages the billing customers of a business.
  FutureOr<bool> Function(String workspaceId) mayManage;

  /// Whether the signed-in person is an admin of a business.
  FutureOr<bool> Function(String workspaceId) isAdminOf;

  /// Told of each new request: the business asked and the link (the inbox notice).
  final void Function(String targetWorkspaceId, String linkId)? onRequested;

  /// Told when an asked link is answered or withdrawn (the notice ends).
  final void Function(String linkId, BillingPartyLinkState state)? onEnded;

  /// Makes the opposite link of a decision; without it nothing is made (a test that needs no pair).
  FakeMirror? mirrorOf;

  /// The own record that fits the business that asks.
  Future<LinkMatch?> Function(String mine, String other)? matchOf;

  /// Told once when a link is confirmed or refused: the business that asked hears the answer.
  FutureOr<void> Function(FakeLinkAnswer answer)? onAnswered;

  /// The signed-in person as who asks in a business.
  Future<FakeAsker?> Function(String workspaceId)? whoAsks;

  @override
  Future<FakeAsker?> askerIn(String workspaceId) async => whoAsks?.call(workspaceId);

  final _order = FakeLinkOrder();

  @override
  Future<void> tellAnswer(FakeLinkAnswer answer) async => onAnswered?.call(answer);

  final DateTime Function() _clock;

  /// Each link with the business that asked and the customer's display name.
  final DemoTable<({String seller, String customer, BillingPartyLink link})>
  _links = DemoTable((l) => l.link.id);
  final Map<String, String> _byRequest = {};
  int _next = 1;

  /// Each code by its text, with the business that made it and the request
  /// it was made by; a code's link once it is used.
  final Map<String, ({String workspaceId, BillingPartyLinkCode code})> _codes = {};
  final Map<String, String> _codeByRequest = {};
  final Map<String, String> _codeOfLink = {};

  /// An error the next call raises, once.
  Object? failNext;

  /// The calls made, for tests.
  final List<String> calls = [];

  /// The business a typed code names, the code left as it is; null for a code that names no business
  /// [askingWorkspaceId] can ask (unknown, used, expired, revoked or its own).
  String? businessOfCode(String typed, String askingWorkspaceId) {
    final made = _codes[billingPartyLinkCodeOf(typed) ?? ''];
    final open = made != null && made.code.stateAt(_clock()) == BillingPartyLinkCodeState.open;
    return open && made.workspaceId != askingWorkspaceId ? made.workspaceId : null;
  }

  /// A code used for a link of a teacher or a supplier (1108): the business it names, the code then used; null for a
  /// code that does not work, as [businessOfCode] says.
  String? useCode(String typed, String askingWorkspaceId) {
    final business = businessOfCode(typed, askingWorkspaceId);
    if (business != null) _markUsed(billingPartyLinkCodeOf(typed)!);
    return business;
  }

  /// Notes that [code] was used now.
  void _markUsed(String code) {
    final made = _codes[code]!;
    _codes[code] = (workspaceId: made.workspaceId, code: _with(made.code, usedAt: _clock()));
  }

  @override
  String? recordOfRequest(String mine, String requestId) {
    final id = _byRequest['$mine/$requestId'];
    return id == null ? null : _find(id).link.subjectId;
  }

  @override
  Future<({String id, BillingPartyLinkState state})> askFor(
    String mine,
    String recordId,
    String name,
    String code,
    String requestId,
  ) async {
    customerNames.putIfAbsent(recordId, () => name);
    final link = await request(mine, recordId, code, requestId);
    return (id: link.id, state: link.state);
  }

  void _check() {
    final failure = failNext;
    if (failure != null) {
      failNext = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
  }

  Never _refuse(BillingPartyLinkRefusalKind kind) =>
      throw BillingPartyLinkRefusal(kind);

  /// What the seller set at one of its links: whether what the customer sends about orders is taken over by itself.
  LinkAutoAccept? Function(String linkId) autoAcceptOf = (_) => null;

  /// A link as it stands, seeded (the Demo's verified Lindner Beratung).
  void seed(String seller, String customerName, BillingPartyLink link) =>
      _links.add((seller: seller, customer: customerName, link: link));

  /// A link its business already confirmed (the Demo's seeded one), named by
  /// plain values so a seed needs no link type of its own; the customer's name
  /// is the one [customerNames] holds.
  void seedConfirmed({
    required String linkId,
    required String seller,
    required String subjectId,
    required String targetWorkspaceId,
    required DateTime requestedAt,
    required DateTime decidedAt,
  }) => seed(
    seller,
    customerNames[subjectId] ?? subjectId,
    BillingPartyLink(
      id: linkId,
      subjectId: subjectId,
      targetWorkspaceId: targetWorkspaceId,
      state: BillingPartyLinkState.confirmed,
      requestedAt: requestedAt,
      decidedAt: decidedAt,
    ),
  );

  /// A link that still waits for the answer of its business, named by plain values as [seedConfirmed] names one.
  void seedRequested({
    required String linkId,
    required String seller,
    required String subjectId,
    required String targetWorkspaceId,
    required DateTime requestedAt,
  }) => seed(
    seller,
    customerNames[subjectId] ?? subjectId,
    BillingPartyLink(
      id: linkId,
      subjectId: subjectId,
      targetWorkspaceId: targetWorkspaceId,
      state: BillingPartyLinkState.requested,
      requestedAt: requestedAt,
    ),
  );

  /// The display names of the seller's customers, for [request].
  final Map<String, String> customerNames = {};

  @override
  Future<List<BillingPartyLink>> linksOf(String workspaceId) async {
    calls.add('linksOf');
    _check();
    return [
      for (final l in _links.reversed)
        // #4640 -- a confirmed link names the business it reaches (1101)
        if (l.seller == workspaceId && l.link.state == BillingPartyLinkState.confirmed)
          BillingPartyLink(
            id: l.link.id,
            subjectId: l.link.subjectId,
            targetWorkspaceId: l.link.targetWorkspaceId,
            state: l.link.state,
            requestedAt: l.link.requestedAt,
            decidedAt: l.link.decidedAt,
            revokedAt: l.link.revokedAt,
            business: businesses[l.link.targetWorkspaceId] ?? '',
            autoAccept: autoAcceptOf(l.link.id),
          )
        else if (l.seller == workspaceId)
          l.link,
    ];
  }

  @override
  Future<List<AskedBillingPartyLink>> askedOf(String workspaceId) async {
    calls.add('askedOf');
    _check();
    if (!await isAdminOf(workspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.notAllowed);
    }
    return [
      for (final l in _links.reversed)
        if (l.link.targetWorkspaceId == workspaceId)
          AskedBillingPartyLink(
            id: l.link.id,
            seller: businesses[l.seller] ?? '',
            customer: l.customer,
            state: l.link.state,
            requestedAt: l.link.requestedAt,
            decidedAt: l.link.decidedAt,
            revokedAt: l.link.revokedAt,
            match: l.link.isLive && FakeBusinessLinkRepository.agrees(_order.askerOf(l.link.id))
                ? await matchOf?.call(workspaceId, l.seller)
                : null,
          ),
    ];
  }

  @override
  Future<BillingPartyLink> request(
    String workspaceId,
    String subjectId,
    String code,
    String requestId,
  ) async {
    calls.add('request');
    _check();
    if (!await mayManage(workspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.notAllowed);
    }
    final typed = billingPartyLinkCodeOf(code) ?? '';
    final replayed = _byRequest['$workspaceId/$requestId'];
    if (replayed != null) {
      final link = _find(replayed).link;
      if (link.subjectId != subjectId || _codeOfLink[link.id] != typed) {
        _refuse(BillingPartyLinkRefusalKind.conflict);
      }
      return link;
    }
    if (!customerNames.containsKey(subjectId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    final targetWorkspaceId =
        businessOfCode(typed, workspaceId) ?? _refuse(BillingPartyLinkRefusalKind.unknownBusiness);
    for (final l in _links) {
      if (l.link.subjectId == subjectId &&
          l.link.targetWorkspaceId == targetWorkspaceId &&
          l.link.isLive) {
        return l.link;
      }
    }
    final link = BillingPartyLink(
      id: 'link-${_next++}',
      subjectId: subjectId,
      targetWorkspaceId: targetWorkspaceId,
      state: BillingPartyLinkState.requested,
      requestedAt: _clock(),
    );
    _links.add((seller: workspaceId, customer: customerNames[subjectId]!, link: link));
    _byRequest['$workspaceId/$requestId'] = link.id;
    _codeOfLink[link.id] = typed;
    _markUsed(typed);
    _order.ask(link.id, await askerIn(workspaceId));
    onRequested?.call(targetWorkspaceId, link.id);
    return link;
  }

  @override
  Future<MirrorOutcome> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  }) async {
    calls.add('decide');
    _check();
    final i = _indexOf(linkId);
    final l = _links[i];
    if (!await isAdminOf(l.link.targetWorkspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    checkMirror(mirror, accept: accept);
    final next = accept
        ? BillingPartyLinkState.confirmed
        : BillingPartyLinkState.refused;
    final again = l.link.state == next;
    if (!again && l.link.state != BillingPartyLinkState.requested) {
      _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
    }
    if (!again) {
      _answerAt(i, next);
      await onAnswered?.call((
        asker: l.seller,
        by: _order.askerOf(linkId),
        linkId: linkId,
        subjectKind: 'customer',
        state: next,
      ));
    }
    return await mirrorOf?.call(linkId, l.link.targetWorkspaceId, l.seller, mirror, again: again) ?? MirrorOutcome.none;
  }

  /// Answers the asked link at [i] and ends its notice.
  void _answerAt(int i, BillingPartyLinkState next) {
    final l = _links[i];
    _links[i] = (seller: l.seller, customer: l.customer, link: l.link.withState(next, _clock()));
    if (next == BillingPartyLinkState.refused) _order.takeBack(l.link.id);
    onEnded?.call(l.link.id, next);
  }

  @override
  Iterable<FakeLinkRow> get rows => [
    for (final l in _links)
      (
          id: l.link.id,
          mine: l.seller,
          other: l.link.targetWorkspaceId,
          recordId: l.link.subjectId,
          state: l.link.state,
          asked: _order.askedAt(l.link.id),
          takenBack: _order.takenBackAt(l.link.id),
          askedBy: _order.askerOf(l.link.id),
        ),
  ];

  @override
  String putOpposite(String mine, String other, String recordId, String name, FakeAsker? by, {required bool confirm}) {
    final live = _links.where(
      (l) => l.link.isLive && l.seller == mine && l.link.targetWorkspaceId == other && l.link.subjectId == recordId,
    );
    if (live.isEmpty) {
      customerNames[recordId] = name;
      final link = BillingPartyLink(
        id: 'link-${_next++}',
        subjectId: recordId,
        targetWorkspaceId: other,
        state: confirm ? BillingPartyLinkState.confirmed : BillingPartyLinkState.requested,
        requestedAt: _clock(),
        decidedAt: confirm ? _clock() : null,
      );
      _links.add((seller: mine, customer: name, link: link));
      _order.ask(link.id, by);
      if (!confirm) onRequested?.call(other, link.id);
      return link.id;
    }
    final standing = live.first.link;
    if (confirm && standing.state == BillingPartyLinkState.requested) {
      _answerAt(_indexOf(standing.id), BillingPartyLinkState.confirmed);
    }
    return standing.id;
  }

  /// Whether [seller] holds the business [target] as its customer by a confirmed link. It asks nobody's right: the buyer's
  /// refusal reads it, who sees nothing of the seller's customers.
  bool holdsAsCustomer(String seller, String target) => _links.any(
    (l) => l.seller == seller && l.link.targetWorkspaceId == target && l.link.state == BillingPartyLinkState.confirmed,
  );

  @override
  Future<void> revoke(String linkId) async {
    calls.add('revoke');
    _check();
    final i = _indexOf(linkId);
    final l = _links[i];
    final own = await mayManage(l.seller);
    if (!own && !await isAdminOf(l.link.targetWorkspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    if (l.link.state == BillingPartyLinkState.revoked) return;
    if (l.link.state == BillingPartyLinkState.refused) {
      _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
    }
    _links[i] = (
      seller: l.seller,
      customer: l.customer,
      link: l.link.withState(BillingPartyLinkState.revoked, _clock()),
    );
    if (!own) _order.takeBack(linkId);
    if (l.link.state == BillingPartyLinkState.requested) {
      onEnded?.call(linkId, BillingPartyLinkState.revoked);
    }
  }

  @override
  Future<List<BillingPartyLinkCode>> codesOf(String workspaceId) async {
    calls.add('codesOf');
    _check();
    if (!await isAdminOf(workspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.notAllowed);
    }
    return [
      for (final c in _codes.values.toList().reversed)
        if (c.workspaceId == workspaceId) c.code,
    ];
  }

  @override
  Future<MadeBillingPartyLinkCode> makeCode(
    String workspaceId,
    String requestId,
  ) async {
    calls.add('makeCode');
    _check();
    if (!await isAdminOf(workspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.notAllowed);
    }
    final known = _codeByRequest['$workspaceId/$requestId'];
    if (known != null) return (code: _codes[known]!.code, text: null);
    final text = 'DK${(_next++).toString().padLeft(8, '0')}';
    final now = _clock();
    final code = BillingPartyLinkCode(
      id: 'code-$text',
      createdAt: now,
      expiresAt: now.add(codeLifetime),
    );
    _codes[text] = (workspaceId: workspaceId, code: code);
    _codeByRequest['$workspaceId/$requestId'] = text;
    return (code: code, text: '${text.substring(0, 5)}-${text.substring(5)}');
  }

  @override
  Future<void> revokeCode(String codeId) async {
    calls.add('revokeCode');
    _check();
    final entry = _codes.entries.where((e) => e.value.code.id == codeId).firstOrNull;
    if (entry == null || !await isAdminOf(entry.value.workspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    final c = entry.value.code;
    if (c.revokedAt != null || c.usedAt != null) return;
    _codes[entry.key] = (workspaceId: entry.value.workspaceId, code: _with(c, revokedAt: _clock()));
  }

  /// How long a code lives, as the server makes it (1059).
  static const codeLifetime = Duration(days: 14);

  static BillingPartyLinkCode _with(BillingPartyLinkCode c, {DateTime? usedAt, DateTime? revokedAt}) =>
      BillingPartyLinkCode(
        id: c.id,
        createdAt: c.createdAt,
        expiresAt: c.expiresAt,
        revokedAt: revokedAt ?? c.revokedAt,
        usedAt: usedAt ?? c.usedAt,
      );

  ({String seller, String customer, BillingPartyLink link}) _find(String id) =>
      _links[_indexOf(id)];

  int _indexOf(String linkId) {
    final i = _links.indexOfId(linkId);
    if (i < 0) _refuse(BillingPartyLinkRefusalKind.unknown);
    return i;
  }
}

/// The Demo's deliveries to linked businesses: the server's rules over the visitor's own invoices and links.
class FakeLinkedInvoices implements LinkedInvoiceRepository {
  /// Reads the open business with [workspaceId], its invoices with [invoicesOf] and its customers' links with [linksOf].
  /// [arrive] hands an invoice to the business linked; [delivered] keeps what was sent for the whole visit.
  FakeLinkedInvoices({
    required this.workspaceId,
    required this.invoicesOf,
    required this.linksOf,
    required this.now,
    this.arrive,
    this.readBySeller,
    Map<String, Map<String, LinkedInvoiceDelivery>>? delivered,
  }) : _delivered = delivered ?? {};

  final String? Function() workspaceId;
  final Future<List<Invoice>> Function(String workspaceId) invoicesOf;
  final Future<List<BillingPartyLink>> Function(String workspaceId) linksOf;
  final DateTime Function() now;

  /// Puts an invoice into the inbox of the business behind its link, and answers what the server would; null: it always gets there.
  final Future<LinkedDeliveryState> Function(Invoice invoice, BillingPartyLink link)? arrive;

  /// A delivery with what the buyer lets its supplier read of it; null: what became of it is not said.
  final LinkedInvoiceDelivery Function(String invoiceId, LinkedInvoiceDelivery delivery)? readBySeller;

  /// When and where each invoice was sent first, by the business that sent it.
  final Map<String, Map<String, LinkedInvoiceDelivery>> _delivered;

  /// Notes the [delivery] of the invoice [invoiceId] of [workspaceId], made before the visitor came.
  void seedDelivered(String workspaceId, String invoiceId, LinkedInvoiceDelivery delivery) =>
      (_delivered[workspaceId] ??= {})[invoiceId] = delivery;

  @override
  Future<LinkedAnswer> deliver(String invoiceId, String requestId, {String? businessId, bool ofSeveral = false}) async {
    final space = workspaceId();
    final invoices = space == null ? const <Invoice>[] : await invoicesOf(space);
    final invoice = invoices.where((i) => i.id == invoiceId).firstOrNull;
    if (space == null || invoice == null || invoice.isVoided) throw StateError('unknown invoice');
    final sent = _delivered[space] ??= {};
    LinkedAnswer said(LinkedDeliveryState state, [String business = '']) => (state: state, business: business);
    // the first delivery of the invoice or of a credit note of it decides for all
    final root = invoice.creditOfInvoiceId ?? invoice.id;
    final first = [
      for (final i in invoices)
        if (i.id == root || i.creditOfInvoiceId == root) ?sent[i.id],
    ].firstOrNull;
    if (first != null && businessId != null && businessId != first.businessId) {
      return said(LinkedDeliveryState.otherBusiness, first.business);
    }
    // said once, it stays said, and arrives once
    if (sent.containsKey(invoiceId)) return said(LinkedDeliveryState.delivered);
    final linked = confirmedLinks(await linksOf(space))[invoice.memberId] ?? const [];
    final to = first?.businessId ?? businessId;
    if (to == null && linked.length > 1) return said(LinkedDeliveryState.choose);
    final link = linked.where((l) => to == null || l.targetWorkspaceId == to).firstOrNull;
    final state = link == null
        ? LinkedDeliveryState.noLink
        : await arrive?.call(invoice, link) ?? LinkedDeliveryState.delivered;
    if (state == LinkedDeliveryState.noLink && first != null) return said(LinkedDeliveryState.ended, first.business);
    if (link != null && state == LinkedDeliveryState.delivered) {
      sent[invoiceId] = LinkedInvoiceDelivery(now(), businessId: link.targetWorkspaceId, business: link.business);
    }
    return said(state);
  }

  @override
  Future<Map<String, LinkedInvoiceDelivery>?> deliveriesOf(String workspaceId) async => {
    for (final MapEntry(key: id, value: delivery) in {...?_delivered[workspaceId]}.entries)
      id: readBySeller?.call(id, delivery) ?? delivery,
  };
}
