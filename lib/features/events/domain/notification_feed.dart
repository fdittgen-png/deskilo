// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #581 — ONE mixed, date-sorted notification feed. Messages (member
// notes) and workspace events used to live in two separate blocks; now
// both become [FeedItem]s filtered by CATEGORY × READ STATE and sorted
// chronologically. All of it is pure so the exact mixing/filter rules
// are unit-testable without a widget tree.
import 'package:meta/meta.dart';
import '../../workspace/domain/member_note.dart';
import 'workspace_event.dart';

/// What kind of notification a feed row is — the user-facing filter
/// axis. Coarser than [EventType] on purpose: twelve type chips were
/// noise, five categories are a choice.
enum NotificationCategory {
  messages('messages'),
  reservations('reservations'),
  checkIns('check_ins'),
  money('money'),
  members('members');

  const NotificationCategory(this.wire);

  /// Stable id used in the persisted filter — enum NAMES may be
  /// renamed by a refactor, the stored preference must survive it.
  final String wire;

  static NotificationCategory? fromWire(String value) {
    for (final category in values) {
      if (category.wire == value) return category;
    }
    return null;
  }
}

/// The read-state axis: everything, only new, only already-read.
enum ReadFilter { all, unread, read }

/// The optional regrouping axis (#598): the flat feed can fold into
/// groups by category, calendar day or acting member. `none` is the
/// default — exactly the pre-#598 flat list.
enum FeedGrouping { none, type, date, user }

/// Sort direction of the mixed feed.
enum FeedSort { newestFirst, oldestFirst }

/// The persisted filter choice (#581): survives app restarts so the
/// bell opens exactly the way it was left. Empty [categories] = all.
class NotificationFilterState {
  const NotificationFilterState({
    this.categories = const {},
    this.read = ReadFilter.all,
    this.sort = FeedSort.newestFirst,
    this.grouping = FeedGrouping.none,
  });

  final Set<NotificationCategory> categories;
  final ReadFilter read;
  final FeedSort sort;
  final FeedGrouping grouping;

  NotificationFilterState copyWith({
    Set<NotificationCategory>? categories,
    ReadFilter? read,
    FeedSort? sort,
    FeedGrouping? grouping,
  }) =>
      NotificationFilterState(
        categories: categories ?? this.categories,
        read: read ?? this.read,
        sort: sort ?? this.sort,
        grouping: grouping ?? this.grouping,
      );

  /// Wire form: `messages,reservations|unread|newestFirst|type`.
  String encode() => [
        categories.map((c) => c.wire).join(','),
        read.name,
        sort.name,
        grouping.name,
      ].join('|');

  /// Tolerant of anything: an unknown or mangled stored value falls
  /// back to the default rather than crashing the bell screen.
  static NotificationFilterState decode(String? raw) {
    if (raw == null || raw.isEmpty) return const NotificationFilterState();
    final parts = raw.split('|');
    final categories = <NotificationCategory>{
      for (final wire in parts.first.split(','))
        ?NotificationCategory.fromWire(wire),
    };
    final read = parts.length > 1
        ? ReadFilter.values
                .where((r) => r.name == parts[1])
                .firstOrNull ??
            ReadFilter.all
        : ReadFilter.all;
    final sort = parts.length > 2
        ? FeedSort.values.where((s) => s.name == parts[2]).firstOrNull ??
            FeedSort.newestFirst
        : FeedSort.newestFirst;
    // A pre-#598 stored value has three parts — it simply stays flat.
    final grouping = parts.length > 3
        ? FeedGrouping.values
                .where((g) => g.name == parts[3])
                .firstOrNull ??
            FeedGrouping.none
        : FeedGrouping.none;
    return NotificationFilterState(
      categories: categories,
      read: read,
      sort: sort,
      grouping: grouping,
    );
  }
}

const _moneyEvents = <EventType>{
  EventType.payment,
  EventType.usageCorrection,
  EventType.usageRecordDelete,
  EventType.paymentTermsChange,
  EventType.expenseRepartition,
  EventType.expenseSchedule,
  EventType.expense,
  EventType.adjustment,
  EventType.serviceCharge,
  EventType.invoicePayment,
  // #2380 — the record of a match undone: Money, and no payment in itself.
  EventType.invoicePaymentReversed,
  EventType.invoiceWriteoff,
  EventType.invoiceReminder,
  EventType.invoiceIssued,
  EventType.priceNegotiation,
  EventType.invoiceIssue,
  EventType.invoiceVoid,
  EventType.refund,
  EventType.leaseChange,
  EventType.commitmentVariance,
  EventType.paymentInstructionsChange,
  EventType.settlementReview,
  EventType.credentialChange,
  EventType.paymentAttemptUnreadable,
  EventType.stockCountOverdue,
  // #4294 — stock and purchases are the Money area
  EventType.stockLow,
  EventType.einvoiceOutcomeUnknown,
  // #4168 — a customer link asked by a business that bills this one
  EventType.billingPartyLinkRequested,
  // #3855, #4690 — a supplier linked to a member; roles left without their person
  EventType.supplierPartyLink,
  EventType.soleDecision,
  EventType.memberRolesLeft,
  EventType.partyLinkRequested, // #4690 a teacher's or supplier's link asked of this business
};

/// The category a workspace event belongs to. A check-in/check-out is a
/// reservation MODIFICATION whose payload status moved to
/// checked_in/completed (0007's trigger records the new status), so the
/// payload — not the type — distinguishes it.
NotificationCategory categoryOfEvent(WorkspaceEvent event) {
  switch (event.type) {
    case EventType.reservation:
    case EventType.spaceReservation:
      final status = event.payload['status'] as String?;
      if (status == 'checked_in' || status == 'completed') {
        return NotificationCategory.checkIns;
      }
      return NotificationCategory.reservations;
    case EventType.reservationDelete:
    case EventType.quota:
      return NotificationCategory.reservations;
    case final type when _moneyEvents.contains(type):
      return NotificationCategory.money;
    case EventType.roleChange:
    case EventType.memberJoin:
    // #982 — acts on a membership or on the matrix.
    case EventType.memberStatusChange:
    case EventType.subscriptionChange:
    case EventType.matrixChange:
    case EventType.badgeSecurityAlert:
    case EventType.kioskDevice:
    case EventType.privacyIncident:
      return NotificationCategory.members;
    // #1088 — a type this build does not know still belongs somewhere.
    // Reservations is the feed's general bucket, not a claim about it.
    default:
      return NotificationCategory.reservations;
  }
}

/// One row of the mixed feed. [unread] is per-device: notes ride the
/// server read receipts (#539), events compare against the last time
/// this device opened the bell.
sealed class FeedItem {
  const FeedItem({
    required this.at,
    required this.unread,
    required this.category,
  });

  final DateTime at;
  final bool unread;
  final NotificationCategory category;
}

class NoteFeedItem extends FeedItem {
  const NoteFeedItem(this.note, {required super.at, required super.unread})
      : super(category: NotificationCategory.messages);

  final MemberNote note;
}

class EventFeedItem extends FeedItem {
  const EventFeedItem(
    this.event, {
    required super.at,
    required super.unread,
    required super.category,
    this.count = 1,
    this.unreadCount = 0,
  });

  final WorkspaceEvent event;

  /// How many of the [count] events are unread: a fold that straddles the
  /// seen cutoff within one minute is partly read.
  final int unreadCount;

  /// How many identical events this row stands for (#3067): the same type,
  /// verb, actor, subject and status in the same minute.
  final int count;
}

/// Whether [b] repeats [a]: nothing a reader could tell apart but the
/// instant, and that to the minute. A pending event is never a repeat — each
/// one is a decision someone has to take.
bool _repeats(EventFeedItem a, EventFeedItem b) {
  final x = a.event;
  final y = b.event;
  bool sameMinute(DateTime p, DateTime q) =>
      p.year == q.year &&
      p.month == q.month &&
      p.day == q.day &&
      p.hour == q.hour &&
      p.minute == q.minute;
  return x.status != EventStatus.pending &&
      y.status != EventStatus.pending &&
      x.type == y.type &&
      x.action == y.action &&
      x.status == y.status &&
      x.actorMemberId == y.actorMemberId &&
      x.subjectMemberId == y.subjectMemberId &&
      x.payload.toString() == y.payload.toString() &&
      sameMinute(a.at.toUtc(), b.at.toUtc());
}

/// Folds consecutive identical events of an already-sorted feed into one
/// row with a count (#3067); the row is unread when any of them is.
List<FeedItem> _collapseRepeats(List<FeedItem> feed) {
  final out = <FeedItem>[];
  for (final item in feed) {
    final last = out.isEmpty ? null : out.last;
    if (item is EventFeedItem && last is EventFeedItem && _repeats(last, item)) {
      out[out.length - 1] = EventFeedItem(
        last.event,
        at: last.at,
        unread: last.unread || item.unread,
        category: last.category,
        count: last.count + item.count,
        unreadCount: last.unreadCount + item.unreadCount,
      );
    } else {
      out.add(item);
    }
  }
  return out;
}

/// Mixes notes and events into one date-sorted feed under the user's
/// filter. [eventsSeenBefore] is the previous bell-open stamp: events
/// created after it count as unread; a device that never opened the
/// bell (null) treats history as read — a first launch must not shout
/// "300 new".
List<FeedItem> buildNotificationFeed({
  required List<WorkspaceEvent> events,
  required List<MemberNote> notes,
  required Set<String> unreadNoteIds,
  required DateTime? eventsSeenBefore,
  required NotificationFilterState filter,
  DateTime? Function(NotificationCategory)? seenForCategory,
}) {
  bool isNew(WorkspaceEvent event) {
    final cutoff = seenForCategory?.call(categoryOfEvent(event)) ?? eventsSeenBefore;
    return cutoff != null && event.createdAt.isAfter(cutoff);
  }
  final items = <FeedItem>[
    for (final note in notes)
      NoteFeedItem(
        note,
        at: note.createdAt,
        unread: unreadNoteIds.contains(note.id),
      ),
    for (final event in events)
      EventFeedItem(
        event,
        at: event.createdAt,
        unread: isNew(event),
        category: categoryOfEvent(event),
        unreadCount: isNew(event) ? 1 : 0,
      ),
  ];
  final filtered = items.where((item) {
    if (filter.categories.isNotEmpty &&
        !filter.categories.contains(item.category)) {
      return false;
    }
    return switch (filter.read) {
      ReadFilter.all => true,
      ReadFilter.unread => item.unread,
      ReadFilter.read => !item.unread,
    };
  }).toList()
    ..sort(
      (a, b) => filter.sort == FeedSort.newestFirst
          ? b.at.compareTo(a.at)
          : a.at.compareTo(b.at),
    );
  return _collapseRepeats(filtered);
}

/// How many unread things the feed shows (#3067): a collapsed row counts
/// as the events it stands for, so the header equals what the list holds.
@visibleForTesting
int unreadFeedCount(List<FeedItem> feed) => feed.fold(
      0,
      (sum, item) =>
          item is EventFeedItem
              ? sum + item.unreadCount
              : (item.unread ? sum + 1 : sum),
    );

/// The number the bell badge and the inbox header both say (#3067): the
/// decisions waiting for the reader plus the unread things the list shows.
int inboxAttentionCount({required int pending, required List<FeedItem> feed}) =>
    pending + unreadFeedCount(feed);

/// One fold of the grouped feed (#598). [key] is what the group IS —
/// a [NotificationCategory] (type), a local-midnight [DateTime] (date)
/// or a member id [String] (user); [id] is its stable widget-key form.
class FeedGroup {
  const FeedGroup({required this.id, required this.key, required this.items});

  final String id;
  final Object key;
  final List<FeedItem> items;
}

/// The acting member of a row: who sent the note / who did the thing.
@visibleForTesting
String feedItemActor(FeedItem item) => switch (item) {
      NoteFeedItem(:final note) => note.fromMemberId,
      EventFeedItem(:final event) => event.actorMemberId,
    };

/// Folds an already-sorted feed into groups (#598). Group order follows
/// first occurrence, so the date sort keeps steering the screen; within
/// a group the feed order survives untouched. `none` returns ONE group
/// carrying the whole feed — the caller just skips the headers.
/// [dayOf] gives an instant's calendar day: the business's (#3659), never
/// the device's.
List<FeedGroup> groupFeed(
  List<FeedItem> feed,
  FeedGrouping grouping, {
  required DateTime Function(DateTime instant) dayOf,
}) {
  if (grouping == FeedGrouping.none) {
    return [FeedGroup(id: 'all', key: 'all', items: feed)];
  }
  (String, Object) keyOf(FeedItem item) {
    switch (grouping) {
      case FeedGrouping.type:
        return (item.category.wire, item.category);
      case FeedGrouping.date:
        final day = dayOf(item.at);
        return (day.toIso8601String().split('T').first, day);
      case FeedGrouping.user:
        final actor = feedItemActor(item);
        return (actor, actor);
      case FeedGrouping.none:
        return ('all', 'all');
    }
  }

  final groups = <String, FeedGroup>{};
  for (final item in feed) {
    final (id, key) = keyOf(item);
    (groups[id] ??= FeedGroup(id: id, key: key, items: []))
        .items
        .add(item);
  }
  return groups.values.toList();
}
