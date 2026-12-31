// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2554 C2 — the Overview's three sections as pure functions of what was
// loaded: the next commitment out of My reservations' composition (#2553),
// what needs attention out of my own documents, conversations and
// requests, each record once, and the first spaces of My spaces. Nothing
// here reads a server; a source that was not read is the caller's state to
// say, never an empty list here.
import '../../../core/data/host_composition.dart';
import '../../../core/data/host_read.dart';
import '../../directory/domain/messenger.dart';
import '../../reservations/domain/my_reservations.dart' show MyReservationsSource;
import '../../reservations/domain/my_reservations_composition.dart';
import '../../reservations/domain/reservation.dart';
import '../../sessions/domain/my_sessions.dart' show MySessionItem, MySessionsComposition;
import '../domain/personal_commitment.dart';
import '../domain/personal_workspace_refs.dart';
import 'personal_commitments.dart';

/// Where the search for the next commitment stands.
class NextCommitment {
  const NextCommitment({
    required this.commitment,
    required this.reading,
    required this.complete,
    required this.failed,
    this.alsoOpen = const [],
  });

  /// The classes and appointments beside [commitment] whose check-in is open now, the soonest first: the person can be
  /// expected in two places in the same hour.
  final List<PersonalCommitment> alsoOpen;

  /// The earliest own commitment that is still to come and stands — neither
  /// cancelled, released nor over; null while none was found.
  final PersonalCommitment? commitment;

  /// A host's first page is still being read: an earlier booking may come.
  final bool reading;

  /// Every host answered and none has a further page: an empty answer is
  /// "none in this period", nothing more.
  final bool complete;

  /// The hosts whose commitments could not be read.
  final List<CommitmentSourceFailure> failed;
}

/// A source whose commitments could not be read: the installation to retry
/// and the names of the businesses it holds ([labels] empty when it names
/// none).
class CommitmentSourceFailure {
  const CommitmentSourceFailure({required this.sourceId, required this.labels});

  final String sourceId;
  final List<String> labels;
}

/// A booking that still holds its place: what a person has to turn up for.
bool _unsupported(Object? failure) => failure is HostReadRefused && failure.failure == HostReadFailure.unsupported;

bool _stands(ReservationStatus status) =>
    status == ReservationStatus.reserved ||
    status == ReservationStatus.checkedIn;

/// The earliest commitment of [composition] (the place bookings) and, #3634, of [sessions] (the classes the person
/// holds a place in) that still stands at [now], or at the moment [nowOf] its business where one stands on another date: the
/// earliest is then the one that comes soonest there; a host of either that is still read, has more or failed says so.
NextCommitment nextCommitmentOf(
  MyReservationsComposition composition,
  DateTime now, {
  MySessionsComposition? sessions,
  DateTime Function(String businessId)? nowOf,
}) {
  DateTime at(String business) => nowOf?.call(business) ?? now;
  PersonalCommitment? commitment;
  Duration ahead(PersonalCommitment c) => c.startsAt.difference(at(c.businessId));
  for (final e in composition.visible) {
    final there = at(e.item.workspaceId);
    if (!_stands(e.item.status) || !e.item.endsAt.isAfter(there)) continue;
    final booking = commitmentOfReservation(e.item, now: there, source: e.source, zone: e.zone);
    final earlier = commitment;
    if (earlier == null || ahead(booking) < ahead(earlier)) commitment = booking;
  }
  for (final e in sessions?.visible ?? const <HostEntry<MySessionItem>>[]) {
    final session = commitmentOfSession(e.item, now: at(e.item.workspaceId), source: e.source, zone: e.zone);
    if (session == null || !session.stands) continue;
    final earlier = commitment;
    if (earlier == null || ahead(session) < ahead(earlier)) commitment = session;
  }
  // A host of an older release has no sessions to read: it supplies none, it did not fail.
  final slots = <HostSlot<MyReservationsSource, HostRow, Object?>>[
    ...composition.slots,
    for (final s in sessions?.slots ?? const <HostSlot<MyReservationsSource, MySessionItem, HostCursor>>[])
      if (!_unsupported(s.failure)) s,
  ];
  return NextCommitment(
    commitment: commitment,
    alsoOpen: _openBeside(commitment, sessions, at),
    reading: composition.reading || (sessions?.reading ?? false),
    complete: slots.every((s) => s.state == HostSlotState.read && !s.hasMore),
    // A host that failed for both lists is named once.
    failed: [
      for (final s in {
        for (final s in slots)
          if (s.state == HostSlotState.failed) s.installationId: s,
      }.values)
        CommitmentSourceFailure(sourceId: s.installationId, labels: s.source.labels),
    ],
  );
}

/// The classes and appointments of [sessions] beside [next] that stand and can be checked in to at the moment [at] their
/// business, the soonest first.
List<PersonalCommitment> _openBeside(
  PersonalCommitment? next,
  MySessionsComposition? sessions,
  DateTime Function(String businessId) at,
) {
  Duration ahead(PersonalCommitment c) => c.startsAt.difference(at(c.businessId));
  return [
    for (final e in sessions?.visible ?? const <HostEntry<MySessionItem>>[])
      if (commitmentOfSession(e.item, now: at(e.item.workspaceId), source: e.source, zone: e.zone) case final c?
          when c.stands && c.canCheckIn && (c.id != next?.id || c.source != next?.source))
        c,
  ]..sort((a, b) => ahead(a).compareTo(ahead(b)));
}

class OwedDocument {
  const OwedDocument({
    required this.id,
    required this.workspaceId,
    required this.workspaceName,
    required this.number,
    required this.remainingCents,
    required this.currency,
    this.dueOn,
    this.overdue = false,
    this.dueToday = false,
  });

  final String id, workspaceId, workspaceName, number, currency;
  final int remainingCents;

  /// The due day the invoice froze, when it has one.
  final DateTime? dueOn;

  /// Past its due day, on the issuing business's calendar.
  final bool overdue;

  /// On its due day: to be paid today, not late.
  final bool dueToday;
}

/// What one item of Me's Needs attention is about. Named apart from the
/// business's `AttentionKind` (What needs you ranks by it), so that the two
/// lists, which group different things, never read as one enum.
enum PersonalAttentionKind { document, application, conversation }

/// One thing that waits for me, keyed by its qualified source, kind and
/// record: the same record read twice is one item.
class AttentionItem {
  const AttentionItem.document(OwedDocument this.document)
    : kind = PersonalAttentionKind.document,
      conversation = null,
      application = null;

  const AttentionItem.application(PersonalWorkspaceRef this.application)
    : kind = PersonalAttentionKind.application,
      document = null,
      conversation = null;

  const AttentionItem.conversation(InboxEntry this.conversation)
    : kind = PersonalAttentionKind.conversation,
      document = null,
      application = null;

  final PersonalAttentionKind kind;
  final OwedDocument? document;
  final PersonalWorkspaceRef? application;
  final InboxEntry? conversation;

  /// A document past its due day.
  bool get overdue => document?.overdue ?? false;

  String get key => switch (kind) {
    PersonalAttentionKind.document =>
      'document|${document!.workspaceId}|${document!.id}',
    PersonalAttentionKind.application => 'application|${application!.networkId}',
    PersonalAttentionKind.conversation =>
      'conversation|${conversation!.source}'
          '|${conversation!.kind.name}|${conversation!.contextId}',
  };
}

/// My unpaid documents, my requests still undecided where
/// the host itself says so, and my conversations with unread messages that
/// I did not mute or archive — overdue documents first, each record once.
/// A null source was not read and adds nothing.
List<AttentionItem> attentionItems({
  List<OwedDocument>? documents,
  PersonalWorkspaceRefs? refs,
  UnifiedInbox? inbox,
}) {
  final owed = documents ?? const <OwedDocument>[];
  final items = <AttentionItem>[
    for (final d in owed)
      if (d.overdue) AttentionItem.document(d),
    for (final d in owed)
      if (!d.overdue) AttentionItem.document(d),
    for (final r in refs?.refs ?? const <PersonalWorkspaceRef>[])
      if (r.status == RefStatus.pending && r.freshness == RefFreshness.local)
        AttentionItem.application(r),
    for (final e in inbox?.entries ?? const <InboxEntry>[])
      if (e.unread > 0 &&
          !(e.flags?.muted ?? false) &&
          !(e.flags?.archived ?? false))
        AttentionItem.conversation(e),
  ];
  final seen = <String>{};
  return List.unmodifiable([
    for (final item in items)
      if (seen.add(item.key)) item,
  ]);
}
