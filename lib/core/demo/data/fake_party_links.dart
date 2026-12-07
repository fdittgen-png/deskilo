// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- the in-memory links of teachers and suppliers to the businesses they are: the Demo and the widget
// tests read this, with the server's rules of 1108 (the code is one of the business's link codes, shared with the
// billing customers' links: a code that names no business that can be asked is refused one way; a replay answers the
// same link; a live link is the answer; only an admin of the business asked decides; either side ends a link).
import 'dart:async';

import 'package:deskilo/features/money/domain/party_link.dart';

import '../demo_table.dart';

class FakePartyLinkRepository implements PartyLinkRepository {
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

  /// #4690 step 4 -- the classes a teacher held, by the teacher's id: what a host that shares them lets the teacher's
  /// business read.
  List<HeldClass> Function(String practitionerId) classesOf = (_) => const [];

  /// A name the [subjectNames] do not hold (the Demo reads its teachers and suppliers as they are).
  String? Function(String subjectId) nameOf = (_) => null;

  String? _nameOf(String subjectId) => subjectNames[subjectId] ?? nameOf(subjectId);

  FutureOr<bool> Function(String workspaceId, PartyLinkKind kind) mayManage;
  FutureOr<bool> Function(String workspaceId) isAdminOf;

  /// Told of each new request: the business asked and the link (the inbox notice).
  final void Function(String targetWorkspaceId, String linkId)? onRequested;

  /// Told when an asked link is answered or withdrawn (the notice ends).
  final void Function(String linkId)? onEnded;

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
  /// [decidedAt]: the Demo's seed, without the money domain's words.
  void seedConfirmed({
    required String host,
    required String kind,
    required String subjectId,
    required String targetWorkspaceId,
    required DateTime requestedAt,
    required DateTime decidedAt,
    bool hoursShared = false,
  }) => seed(
    host,
    PartyLink(
      id: 'party-link-seed-$subjectId',
      kind: PartyLinkKind.fromWire(kind),
      subjectId: subjectId,
      targetWorkspaceId: targetWorkspaceId,
      state: BillingPartyLinkState.confirmed,
      requestedAt: requestedAt,
      decidedAt: decidedAt,
      business: businesses[targetWorkspaceId] ?? '',
      hoursShared: hoursShared,
    ),
  );

  @override
  Future<List<PartyLink>> linksOf(String workspaceId, PartyLinkKind kind) async {
    if (!await mayManage(workspaceId, kind)) _refuse(BillingPartyLinkRefusalKind.notAllowed);
    return [
      for (final l in _links.reversed)
        if (l.host == workspaceId && l.link.kind == kind) l.link,
    ];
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
    onRequested?.call(target, link.id);
    return link;
  }

  int _indexOf(String linkId) {
    final i = _links.indexOfId(linkId);
    if (i < 0) _refuse(BillingPartyLinkRefusalKind.unknown);
    return i;
  }

  @override
  Future<void> decide(String linkId, {required bool accept}) async {
    calls.add('decide');
    final i = _indexOf(linkId);
    final l = _links[i];
    if (!await isAdminOf(l.link.targetWorkspaceId)) _refuse(BillingPartyLinkRefusalKind.unknown);
    final next = accept ? BillingPartyLinkState.confirmed : BillingPartyLinkState.refused;
    if (l.link.state == next) return;
    if (l.link.state != BillingPartyLinkState.requested) _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
    _links[i] = (
      host: l.host,
      link: l.link.withState(next, _clock(), business: businesses[l.link.targetWorkspaceId] ?? ''),
    );
    onEnded?.call(linkId);
  }

  @override
  Future<void> revoke(String linkId) async {
    calls.add('revoke');
    final i = _indexOf(linkId);
    final l = _links[i];
    if (!await mayManage(l.host, l.link.kind) && !await isAdminOf(l.link.targetWorkspaceId)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    if (l.link.state == BillingPartyLinkState.revoked) return;
    if (l.link.state == BillingPartyLinkState.refused) _refuse(BillingPartyLinkRefusalKind.alreadyDecided);
    _links[i] = (host: l.host, link: l.link.withState(BillingPartyLinkState.revoked, _clock()));
    if (l.link.state == BillingPartyLinkState.requested) onEnded?.call(linkId);
  }

  @override
  Future<void> shareHours(String linkId, {required bool share}) async {
    calls.add('shareHours');
    final i = _indexOf(linkId);
    final l = _links[i];
    if (l.link.kind != PartyLinkKind.teacher ||
        l.link.state != BillingPartyLinkState.confirmed ||
        !await mayManage(l.host, l.link.kind)) {
      _refuse(BillingPartyLinkRefusalKind.unknown);
    }
    _links[i] = (host: l.host, link: l.link.withHoursShared(shared: share));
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
          classes: [
            for (final c in classesOf(link.subjectId))
              if (!c.day.isBefore(from) && !c.day.isAfter(to) && !c.endsAt.isAfter(_clock())) c,
          ],
        ),
    ];
  }
}
