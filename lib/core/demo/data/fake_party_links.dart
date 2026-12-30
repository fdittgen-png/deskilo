// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- the in-memory links of teachers and suppliers to the businesses they are: the Demo and the widget
// tests read this, with the server's rules of 1108 (the code is one of the business's link codes, shared with the
// billing customers' links: a code that names no business that can be asked is refused one way; a replay answers the
// same link; a live link is the answer; only an admin of the business asked decides; either side ends a link).
import 'dart:async';

import 'package:deskilo/features/money/domain/party_link.dart';

import '../demo_table.dart';
import 'fake_business_links.dart';

/// An engagement of a teacher at a host: the supplier it runs through and its days, the last one excluded.
typedef FakeTeacherEngagement = ({String supplierId, DateTime from, DateTime? until});

/// A class held, and the supplier of the engagement it was given under; null for a class without such an engagement.
typedef FakeHeldClass = ({String? supplierId, HeldClass held});

/// The links of teachers and suppliers, in memory; only a supplier's has an opposite.
class FakePartyLinkRepository implements PartyLinkRepository, FakeLinkSide {
  FakePartyLinkRepository({
    required this.businesses,
    required this.useCode,
    FutureOr<bool> Function(String workspaceId, PartyLinkKind kind)? mayManage,
    FutureOr<bool> Function(String workspaceId)? isAdminOf,
    this.onRequested,
    this.onEnded,
    DateTime Function()? clock,
  }) : mayManage = mayManage ?? ((_, _) => true),
       isAdminOf = isAdminOf ?? ((_) => true),
       _clock = clock ?? DateTime.now;

  /// The businesses that exist, by id, with their names.
  final Map<String, String> businesses;

  /// Uses a link code typed by [askingWorkspaceId]: the business it names, or null.
  final String? Function(String typed, String askingWorkspaceId) useCode;

  /// The teachers' and suppliers' names, by id: a subject that is not here is unknown.
  final Map<String, String> subjectNames = {};

  /// #4690 step 4 -- the classes a teacher held, by the teacher's id: of these a host that shares them lets the
  /// teacher's business read those held for it.
  List<FakeHeldClass> Function(String practitionerId) classesOf = (_) => const [];

  /// The engagements of a teacher that run through a supplier of the host.
  List<FakeTeacherEngagement> Function(String host, String practitionerId) engagementsOf = (_, _) => const [];

  /// Whether a host is a test business that had a chosen date while the other business is a real one.
  bool Function(String host, String? target) datedBesideReal = (_, _) => false;

  /// A name the [subjectNames] do not hold (the Demo reads its teachers and suppliers as they are).
  String? Function(String subjectId) nameOf = (_) => null;

  String? _nameOf(String subjectId) => subjectNames[subjectId] ?? nameOf(subjectId);

  FutureOr<bool> Function(String workspaceId, PartyLinkKind kind) mayManage;
  FutureOr<bool> Function(String workspaceId) isAdminOf;

  /// Told of each new request: the business asked and the link (the inbox notice).
  final void Function(String targetWorkspaceId, String linkId)? onRequested;

  /// Told when an asked link is answered or withdrawn (the notice ends).
  final void Function(String linkId)? onEnded;

  /// Makes the opposite link of a decision; without it nothing is made (a test that needs no pair).
  FakeMirror? mirrorOf;

  /// The own record that fits the business that asks.
  Future<LinkMatch?> Function(String mine, String other)? matchOf;

  /// Told once when a link is confirmed or refused: the business that asked hears the answer.
  FutureOr<void> Function(FakeLinkAnswer answer)? onAnswered;

  /// The signed-in person as who asks in a business.
  Future<FakeAsker?> Function(String workspaceId)? whoAsks;

  /// What the host set at one of its links: whether what the supplier sends about orders is taken over by itself.
  LinkAutoAccept? Function(String linkId) autoAcceptOf = (_) => null;

  /// What the supplier of one of the host's links is told of the invoices it sends; null where nothing says it.
  FutureOr<SupplierTold?> Function(String host, String linkId) toldOf = (_, _) => null;

  @override
  Future<FakeAsker?> askerIn(String workspaceId) async => whoAsks?.call(workspaceId);

  final _order = FakeLinkOrder();

  @override
  Future<void> tellAnswer(FakeLinkAnswer answer) async => onAnswered?.call(answer);

  final DateTime Function() _clock;
  final DemoTable<({String host, PartyLink link})> _links = DemoTable((l) => l.link.id);
  final Map<String, String> _byRequest = {};
  final Map<String, String> _codeOfLink = {};
  int _next = 1;

  /// The calls made, in order.
  final List<String> calls = [];

  Never _refuse(BillingPartyLinkRefusalKind kind) => throw BillingPartyLinkRefusal(kind);

  /// A link that stood from the start: the Demo's seed.
  void seed(String host, PartyLink link) => _links.add((host: host, link: link));

  /// A link [host] asked of [targetWorkspaceId] for its teacher or supplier ([kind] as the server writes it), confirmed
  /// on [on]'s days: the Demo's seed, without the money domain's words. With [hoursSharedFrom] a teacher's hours are
  /// shared from that day on.
  void seedConfirmed({
    required String host,
    required String kind,
    required String subjectId,
    required String targetWorkspaceId,
    required ({DateTime asked, DateTime decided}) on,
    DateTime? hoursSharedFrom,
  }) => seed(
    host,
    PartyLink(
      id: 'party-link-seed-$subjectId',
      kind: PartyLinkKind.fromWire(kind),
      subjectId: subjectId,
      targetWorkspaceId: targetWorkspaceId,
      state: BillingPartyLinkState.confirmed,
      requestedAt: on.asked,
      decidedAt: on.decided,
      business: businesses[targetWorkspaceId] ?? '',
      hoursShared: hoursSharedFrom != null,
      hoursSharedFrom: hoursSharedFrom,
    ),
  );

  /// The link [linkId] of [host] to a supplier; null when it has none. It asks nobody's right, as [supplierLinkedTo].
  PartyLink? supplierLink(String host, String linkId) => [
    for (final l in _links)
      if (l.host == host && l.link.kind == PartyLinkKind.supplier && l.link.id == linkId) l.link,
  ].firstOrNull;

  /// The confirmed link of [host] by which its supplier [subjectId] is the business [target]; null without one. It asks
  /// nobody's right, as [supplierLinkedTo].
  String? supplierLinkWith(String host, String subjectId, String target) => [
    for (final l in _links)
      if (l.host == host &&
          l.link.kind == PartyLinkKind.supplier &&
          l.link.subjectId == subjectId &&
          l.link.targetWorkspaceId == target &&
          l.link.state == BillingPartyLinkState.confirmed)
        l.link.id,
  ].firstOrNull;

  /// The supplier of [host] that is the business [target] by a confirmed link; null without one. It asks nobody's right: a
  /// delivery reads it for the seller, who sees nothing of it.
  String? supplierLinkedTo(String host, String target) => [
    for (final l in _links)
      if (l.host == host &&
          l.link.kind == PartyLinkKind.supplier &&
          l.link.targetWorkspaceId == target &&
          l.link.state == BillingPartyLinkState.confirmed)
        l.link.subjectId,
  ].firstOrNull;

  @override
  Future<List<PartyLink>> linksOf(String workspaceId, PartyLinkKind kind) async {
    if (!await mayManage(workspaceId, kind)) _refuse(BillingPartyLinkRefusalKind.notAllowed);
    return [
      for (final l in _links.reversed)
        if (l.host == workspaceId && l.link.kind == kind)
          l.link
              .withHoursShared(
                shared: l.link.hoursShared,
                from: l.link.hoursSharedFrom,
                missing: _missing(workspaceId, l.link),
              )
              .withAutoAccept(autoAcceptOf(l.link.id))
              .withTold(kind == PartyLinkKind.supplier ? await toldOf(workspaceId, l.link.id) : null),
    ];
  }

  /// The engagements of the teacher of [link] at [host] whose supplier is the business of the link, by the supplier's
  /// own confirmed link.
  List<FakeTeacherEngagement> _engagedThrough(String host, PartyLink link) => [
    for (final e in engagementsOf(host, link.subjectId))
      if (_links.any(
        (l) =>
            l.host == host &&
            l.link.kind == PartyLinkKind.supplier &&
            l.link.subjectId == e.supplierId &&
            l.link.targetWorkspaceId == link.targetWorkspaceId &&
            l.link.state == BillingPartyLinkState.confirmed,
      ))
        e,
  ];

  /// What is missing at [host] before an hour of [link] belongs to its business, as the server says it.
  HoursMissing? _missing(String host, PartyLink link) {
    if (!link.hoursShared || link.state != BillingPartyLinkState.confirmed) return null;
    if (datedBesideReal(host, link.targetWorkspaceId)) return HoursMissing.chosenDate;
    if (_engagedThrough(host, link).isNotEmpty) return null;
    return engagementsOf(host, link.subjectId).isEmpty ? HoursMissing.engagement : HoursMissing.supplierLink;
  }

  @override
  Future<List<AskedPartyLink>> askedOf(String workspaceId) async {
    if (!await isAdminOf(workspaceId)) _refuse(BillingPartyLinkRefusalKind.notAllowed);
    return [
      for (final l in _links.reversed)
        if (l.link.targetWorkspaceId == workspaceId)
          AskedPartyLink(
            id: l.link.id,
            kind: l.link.kind,
            host: businesses[l.host] ?? '',
            subject: _nameOf(l.link.subjectId) ?? '',
            state: l.link.state,
            requestedAt: l.link.requestedAt,
            match:
                l.link.isLive &&
                    l.link.kind == PartyLinkKind.supplier &&
                    FakeBusinessLinkRepository.agrees(_order.askerOf(l.link.id))
                ? await matchOf?.call(workspaceId, l.host)
                : null,
          ),
    ];
  }

  @override
  Future<PartyLink> request(
    String workspaceId,
    PartyLinkKind kind,
    String subjectId,
    String code,
    String requestId,
  ) async {
    calls.add('request');
    if (!await mayManage(workspaceId, kind)) _refuse(BillingPartyLinkRefusalKind.notAllowed);
    final typed = billingPartyLinkCodeOf(code) ?? '';
    final replayed = _byRequest['$workspaceId/$requestId'];
    if (replayed != null) {
      final link = _links[_links.indexOfId(replayed)].link;
      if (link.subjectId != subjectId || _codeOfLink[link.id] != typed) {
        _refuse(BillingPartyLinkRefusalKind.conflict);
      }
      return link;
    }
    if (_nameOf(subjectId) == null) _refuse(BillingPartyLinkRefusalKind.unknown);
    final target = useCode(typed, workspaceId) ?? _refuse(BillingPartyLinkRefusalKind.unknownBusiness);
    for (final l in _links) {
      if (l.link.subjectId == subjectId && l.link.targetWorkspaceId == target && l.link.isLive) return l.link;
    }
    final link = PartyLink(
      id: 'party-link-${_next++}',
      kind: kind,
      subjectId: subjectId,
      targetWorkspaceId: target,
      state: BillingPartyLinkState.requested,
      requestedAt: _clock(),
    );
    _links.add((host: workspaceId, link: link));
    _byRequest['$workspaceId/$requestId'] = link.id;
    _codeOfLink[link.id] = typed;
    _order.ask(link.id, await askerIn(workspaceId));
    onRequested?.call(target, link.id);
    return link;
  }

  int _indexOf(String linkId) {
    final i = _links.indexOfId(linkId);
    if (i < 0) _refuse(BillingPartyLinkRefusalKind.unknown);
    return i;
  }

  @override
  Future<MirrorOutcome> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  }) async {
    calls.add('decide');
    final i = _indexOf(linkId);
    final l = _links[i];
    if (!await isAdminOf(l.link.targetWorkspaceId)) _refuse(BillingPartyLinkRefusalKind.unknown);
    final next = accept ? BillingPartyLinkState.confirmed : BillingPartyLinkState.refused;
    checkMirror(mirror, accept: accept, hasOpposite: l.link.kind == PartyLinkKind.supplier);
    final again = l.link.state == next;
    if (!again) {
      if (l.link.state != BillingPartyLinkState.requested) _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
      _answerAt(i, next);
      await onAnswered?.call((
        asker: l.host,
        by: _order.askerOf(linkId),
        linkId: linkId,
        subjectKind: l.link.kind.wire,
        state: next,
      ));
    }
    return await mirrorOf?.call(linkId, l.link.targetWorkspaceId, l.host, mirror, again: again) ?? MirrorOutcome.none;
  }

  /// Answers the asked link at [i]: its state, the business's name once confirmed, and the end of its notice.
  void _answerAt(int i, BillingPartyLinkState next) {
    final l = _links[i];
    _links[i] = (
      host: l.host,
      link: l.link.withState(next, _clock(), business: businesses[l.link.targetWorkspaceId] ?? ''),
    );
    if (next == BillingPartyLinkState.refused) _order.takeBack(l.link.id);
    onEnded?.call(l.link.id);
  }

  @override
  Iterable<FakeLinkRow> get rows => [
    for (final l in _links)
      if (l.link.kind == PartyLinkKind.supplier)
        (
          id: l.link.id,
          mine: l.host,
          other: l.link.targetWorkspaceId,
          recordId: l.link.subjectId,
          state: l.link.state,
          asked: _order.askedAt(l.link.id),
          takenBack: _order.takenBackAt(l.link.id),
          askedBy: _order.askerOf(l.link.id),
        ),
  ];

  @override
  String? recordOfRequest(String mine, String requestId) {
    final id = _byRequest['$mine/$requestId'];
    return rows.where((l) => l.id == id).firstOrNull?.recordId;
  }

  @override
  Future<({String id, BillingPartyLinkState state})> askFor(
    String mine,
    String recordId,
    String name,
    String code,
    String requestId,
  ) async {
    if (_nameOf(recordId) == null) subjectNames[recordId] = name;
    final link = await request(mine, PartyLinkKind.supplier, recordId, code, requestId);
    return (id: link.id, state: link.state);
  }

  /// How many opposite links were written, for their ids.
  int _opposites = 0;

  @override
  String putOpposite(String mine, String other, String recordId, String name, FakeAsker? by, {required bool confirm}) {
    final live = _links.where(
      (l) => l.link.isLive && l.host == mine && l.link.targetWorkspaceId == other && l.link.subjectId == recordId,
    );
    if (live.isEmpty) {
      subjectNames[recordId] = name;
      final asked = PartyLink(
        id: 'party-link-opposite-${++_opposites}',
        kind: PartyLinkKind.supplier,
        subjectId: recordId,
        targetWorkspaceId: other,
        state: BillingPartyLinkState.requested,
        requestedAt: _clock(),
      );
      const confirmed = BillingPartyLinkState.confirmed;
      _links.add((
        host: mine,
        link: confirm ? asked.withState(confirmed, _clock(), business: businesses[other] ?? '') : asked,
      ));
      _order.ask(asked.id, by);
      if (!confirm) onRequested?.call(other, asked.id);
      return asked.id;
    }
    final standing = live.first.link;
    if (confirm && standing.state == BillingPartyLinkState.requested) {
      _answerAt(_indexOf(standing.id), BillingPartyLinkState.confirmed);
    }
    return standing.id;
  }

  @override
  Future<void> revoke(String linkId) async {
    calls.add('revoke');
    final i = _indexOf(linkId);
    final l = _links[i];
    final own = await mayManage(l.host, l.link.kind);
    if (!own && !await isAdminOf(l.link.targetWorkspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    if (l.link.state == BillingPartyLinkState.revoked) return;
    if (l.link.state == BillingPartyLinkState.refused) _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
    _links[i] = (host: l.host, link: l.link.withState(BillingPartyLinkState.revoked, _clock()));
    if (!own) _order.takeBack(linkId);
    if (l.link.state == BillingPartyLinkState.requested) onEnded?.call(linkId);
  }

  @override
  Future<void> shareHours(String linkId, {required bool share, DateTime? from}) async {
    calls.add('shareHours');
    final i = _indexOf(linkId);
    final l = _links[i];
    if (l.link.kind != PartyLinkKind.teacher ||
        l.link.state != BillingPartyLinkState.confirmed ||
        !await mayManage(l.host, l.link.kind)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    final now = _clock();
    final today = DateTime(now.year, now.month, now.day);
    final since = from ?? l.link.hoursSharedFrom ?? today;
    if (share && since.isAfter(today)) _refuse(BillingPartyLinkRefusalKind.conflict);
    _links[i] = (host: l.host, link: l.link.withHoursShared(shared: share, from: since));
  }

  @override
  Future<List<TeacherHours>> hoursOf(String workspaceId, String hostWorkspaceId, DateTime from, DateTime to) async {
    if (to.isBefore(from) || to.difference(from).inDays > 366) _refuse(BillingPartyLinkRefusalKind.conflict);
    final shared = [
      for (final l in _links)
        if (l.host == hostWorkspaceId &&
            l.link.targetWorkspaceId == workspaceId &&
            l.link.kind == PartyLinkKind.teacher &&
            l.link.state == BillingPartyLinkState.confirmed &&
            l.link.hoursShared)
          l.link,
    ];
    if (shared.isEmpty) _refuse(BillingPartyLinkRefusalKind.unknown);
    return [
      for (final link in shared)
        TeacherHours(
          linkId: link.id,
          teacher: _nameOf(link.subjectId) ?? '',
          sharedFrom: link.hoursSharedFrom,
          engagementMissing: !const {null, HoursMissing.chosenDate}.contains(_missing(hostWorkspaceId, link)),
          chosenDate: _missing(hostWorkspaceId, link) == HoursMissing.chosenDate,
          classes: [
            for (final (:supplierId, held: c) in classesOf(link.subjectId))
              if (!datedBesideReal(hostWorkspaceId, workspaceId) &&
                  !c.day.isBefore(from) &&
                  !c.day.isAfter(to) &&
                  !c.endsAt.isAfter(_clock()) &&
                  _heldFor(hostWorkspaceId, link, supplierId, c.day))
                c,
          ],
        ),
    ];
  }

  /// Whether a class of [day] under the engagement through [supplierId] is one the business of [link] reads: inside the
  /// days of that engagement and not before the day the hours are shared from.
  bool _heldFor(String host, PartyLink link, String? supplierId, DateTime day) =>
      !(link.hoursSharedFrom?.isAfter(day) ?? false) &&
      _engagedThrough(host, link).any(
        (e) => e.supplierId == supplierId && !day.isBefore(e.from) && (e.until?.isAfter(day) ?? true),
      );
}
