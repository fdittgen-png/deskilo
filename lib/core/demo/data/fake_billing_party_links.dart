// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- the in-memory links of billing customers to the businesses they
// are: the Demo and the widget tests read this, with the server's rules of
// 1048 and 1059 (a code that names no business that can be asked -- unknown,
// used, expired, revoked or the seller's own -- is refused one way, a replay
// answers the same link, only an admin of the business asked decides, either
// side ends a link, only an admin makes or revokes a code).
import 'dart:async';

import 'package:deskilo/features/money/domain/billing_party_link.dart';

import '../demo_table.dart';

class FakeBillingPartyLinkRepository implements BillingPartyLinkRepository {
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

  /// #4690 -- a code used for a link of a teacher or a supplier (1108): the business it names, the code then used;
  /// null for a code that names no business [askingWorkspaceId] can ask (unknown, used, expired, revoked or its own).
  String? useCode(String typed, String askingWorkspaceId) {
    final code = billingPartyLinkCodeOf(typed) ?? '';
    final made = _codes[code];
    if (made == null ||
        made.workspaceId == askingWorkspaceId ||
        made.code.stateAt(_clock()) != BillingPartyLinkCodeState.open) {
      return null;
    }
    _codes[code] = (workspaceId: made.workspaceId, code: _with(made.code, usedAt: _clock()));
    return made.workspaceId;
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
    final made = _codes[typed];
    if (made == null ||
        made.workspaceId == workspaceId ||
        made.code.stateAt(_clock()) != BillingPartyLinkCodeState.open) {
      _refuse(BillingPartyLinkRefusalKind.unknownBusiness);
    }
    final targetWorkspaceId = made.workspaceId;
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
    _codes[typed] = (workspaceId: made.workspaceId, code: _with(made.code, usedAt: _clock()));
    onRequested?.call(targetWorkspaceId, link.id);
    return link;
  }

  @override
  Future<void> decide(String linkId, {required bool accept}) async {
    calls.add('decide');
    _check();
    final i = _indexOf(linkId);
    final l = _links[i];
    if (!await isAdminOf(l.link.targetWorkspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    final next = accept
        ? BillingPartyLinkState.confirmed
        : BillingPartyLinkState.refused;
    if (l.link.state == next) return;
    if (l.link.state != BillingPartyLinkState.requested) {
      _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
    }
    _links[i] = (seller: l.seller, customer: l.customer, link: l.link.withState(next, _clock()));
    onEnded?.call(linkId, next);
  }

  @override
  Future<void> revoke(String linkId) async {
    calls.add('revoke');
    _check();
    final i = _indexOf(linkId);
    final l = _links[i];
    if (!await mayManage(l.seller) && !await isAdminOf(l.link.targetWorkspaceId)) {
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
