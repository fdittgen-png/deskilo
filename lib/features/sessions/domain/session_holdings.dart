// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3633 (studio S4, PR 4) -- what a person holds in a business: their passes, trials, single sessions and memberships
// (`session_entitlements`, 1073) with the sessions left, the dates they are valid and frozen, and the sessions a
// membership's quota has used in its week or month; and their monthly subscriptions (`session_subscriptions`, 1079) with
// the months billed and the next one billing will take. Each held thing keeps the product as it was sold (its snapshot),
// so a later change of the product changes nothing here. A person reads only their own rows (the `_own` policies).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader, yearMonth;
import 'package:meta/meta.dart';

import '../../../core/time/calendar_days.dart' show calendarDaysBetween;
import 'membership_month.dart';
import 'session_products.dart';

/// A calendar date of the business (`date` columns), as a date-only value.
DateTime _day(String text) {
  final d = DateTime.parse(text);
  return DateTime(d.year, d.month, d.day);
}

DateTime? _dayOrNull(String? text) => text == null ? null : _day(text);

SessionQuotaPeriod? _period(String? wire) => SessionQuotaPeriod.values.where((p) => p.name == wire).firstOrNull;

/// The weekday a quota's week starts on: the server counts ISO weeks (`date_trunc('week', ...)`, Monday), whatever
/// week the reader's calendar shows.
const _quotaWeekStart = 1;

/// The first day of [day]'s [period]: the first day of its ISO week, or the first of its month.
DateTime _quotaPeriodStart(SessionQuotaPeriod period, DateTime day) => switch (period) {
  SessionQuotaPeriod.week => DateTime(day.year, day.month, day.day - (day.weekday - _quotaWeekStart + 7) % 7),
  SessionQuotaPeriod.month => DateTime(day.year, day.month),
};

/// Where a held thing stands.
enum HeldState {
  /// Sold, waiting for its payment to settle.
  pending,
  active,

  /// Taken back by the business.
  revoked;

  static HeldState? of(String wire) => values.where((s) => s.name == wire).firstOrNull;
}

/// Dates a held thing is frozen: it cannot be used, and its end moved by as many days.
@immutable
class HeldFreeze {
  const HeldFreeze({required this.from, required this.to});

  final DateTime from;
  final DateTime to;

  bool covers(DateTime day) => !day.isBefore(from) && !day.isAfter(to);
}

/// One session a held thing paid for and still counts: the use the desk can give back.
@immutable
class HeldUse {
  const HeldUse({required this.id, required this.day});

  final String id;

  /// The business day of the session it paid for.
  final DateTime day;
}

/// One thing a person holds: a pass, a trial, a single session or a membership's month.
@immutable
class HeldEntitlement {
  const HeldEntitlement({
    required this.id,
    required this.kind,
    required this.name,
    required this.state,
    required this.validFrom,
    this.validUntil,
    this.sessions,
    this.sessionsLeft,
    this.quotaPeriod,
    this.quota,
    this.categoryIds = const {},
    this.freezes = const [],
    this.usedOn = const [],
    this.uses = const [],
  });

  /// A row of `session_entitlements` with its freezes and the days of its uses still counted; null when its kind or
  /// state is one this app does not know.
  static HeldEntitlement? fromRow(
    Map<String, Object?> row, {
    List<HeldFreeze> freezes = const [],
    List<DateTime> usedOn = const [],
    List<HeldUse> uses = const [],
  }) {
    final r = JsonReader.of(row, context: 'session_entitlements');
    final product = JsonReader.of(r.objectOrEmpty('product'), context: 'session_entitlements.product');
    final kind = SessionProductKind.of(product.stringOr('kind'));
    final state = HeldState.of(r.stringOr('state'));
    if (kind == null || state == null) return null;
    return HeldEntitlement(
      id: r.string('id'),
      kind: kind,
      name: product.stringOr('name'),
      state: state,
      validFrom: _day(r.string('valid_from')),
      validUntil: _dayOrNull(r.stringOrNull('valid_until')),
      sessions: product.intOrNull('sessions'),
      sessionsLeft: r.intOrNull('sessions_left'),
      quotaPeriod: _period(product.stringOrNull('quota_period')),
      quota: product.intOrNull('quota'),
      categoryIds: {
        for (final c in product.listOrAbsent('category_ids'))
          if (c is String) c,
      },
      freezes: freezes,
      usedOn: usedOn,
      uses: uses,
    );
  }

  final String id;
  final SessionProductKind kind;

  /// The product's name when it was sold.
  final String name;
  final HeldState state;
  final DateTime validFrom;

  /// Its last valid day; null: it runs until the business ends it.
  final DateTime? validUntil;

  /// The sessions it was sold with and those left; null for a membership.
  final int? sessions;
  final int? sessionsLeft;

  /// A membership's quota: [quota] sessions per [quotaPeriod]; both null when it is unlimited.
  final SessionQuotaPeriod? quotaPeriod;
  final int? quota;

  /// The categories of services it was sold for; empty: it covers every class.
  final Set<String> categoryIds;

  /// Its freezes, earliest first.
  final List<HeldFreeze> freezes;

  /// The business days of the sessions it paid for and still counts (a session given back is not one of them).
  final List<DateTime> usedOn;

  /// The same sessions with the use that paid for each, latest first, where the reader was given them (the desk).
  final List<HeldUse> uses;

  bool endedOn(DateTime today) => validUntil != null && validUntil!.isBefore(today);

  bool get usedUp => kind.counted && sessionsLeft == 0;

  /// Whether it can still pay for a session on or after [today]: active, not ended and not used up.
  bool currentOn(DateTime today) => state == HeldState.active && !endedOn(today) && !usedUp;

  /// Whether it can pay for a class of [day]: [currentOn] and begun by then, not frozen that day, and its quota of that
  /// week or month not used up.
  bool paysOn(DateTime day) {
    final used = usedInPeriodOf(day);
    return currentOn(day) && !validFrom.isAfter(day) && frozenOn(day) == null && (used == null || used < quota!);
  }

  /// Whether it covers a class whose service is in the category [categoryId] (null or empty: in none), as the server
  /// decides it: one sold for every class covers it, one sold for some categories only what is in one of them.
  bool covers(String? categoryId) => categoryIds.isEmpty || categoryIds.contains(categoryId);

  /// Whether it can pay for a class of [day] in the category [categoryId]: [paysOn] that day, and it [covers] the class.
  bool paysFor(DateTime day, {required String? categoryId}) => covers(categoryId) && paysOn(day);

  /// Whether it is still to come or in use: [currentOn], or sold and waiting for its payment.
  bool heldOn(DateTime today) => currentOn(today) || (state == HeldState.pending && !endedOn(today));

  /// The freeze [today] falls in, if any.
  HeldFreeze? frozenOn(DateTime today) => freezes.where((f) => f.covers(today)).firstOrNull;

  /// The freezes not over yet on [today].
  List<HeldFreeze> freezesFrom(DateTime today) => [
    for (final f in freezes)
      if (!f.to.isBefore(today)) f,
  ];

  /// The sessions its quota has counted in [today]'s week or month; null when it has no quota.
  int? usedInPeriodOf(DateTime today) {
    final period = quotaPeriod;
    if (period == null || quota == null) return null;
    final start = _quotaPeriodStart(period, today);
    return usedOn.where((d) => _quotaPeriodStart(period, d) == start).length;
  }
}

/// Where a monthly subscription stands.
enum HeldSubscriptionState {
  active,
  paused,
  cancelled;

  static HeldSubscriptionState? of(String wire) => values.where((s) => s.name == wire).firstOrNull;
}

/// A month, `YYYY-MM`, as the server names a billed period.
String billingMonth(DateTime day) => yearMonth(day.year, day.month);

/// One monthly subscription of a person: billed a month at a time by the business.
@immutable
class HeldSubscription {
  const HeldSubscription({
    required this.id,
    required this.name,
    required this.priceMinor,
    required this.currency,
    required this.startDate,
    required this.state,
    this.revision = 1,
    this.endDate,
    this.stateFrom,
    this.quotaPeriod,
    this.quota,
    this.billed = const {},
  });

  /// A row of `session_subscriptions` with the months billed (`session_subscription_periods`); null when its state is
  /// one this app does not know.
  static HeldSubscription? fromRow(Map<String, Object?> row, {Set<String> billed = const {}}) {
    final r = JsonReader.of(row, context: 'session_subscriptions');
    final product = JsonReader.of(r.objectOrEmpty('product'), context: 'session_subscriptions.product');
    final state = HeldSubscriptionState.of(r.stringOr('state'));
    if (state == null) return null;
    return HeldSubscription(
      id: r.string('id'),
      name: product.stringOr('name'),
      priceMinor: product.intOrNull('price_minor') ?? 0,
      currency: product.stringOr('currency'),
      startDate: _day(r.string('start_date')),
      endDate: _dayOrNull(r.stringOrNull('end_date')),
      state: state,
      revision: r.intOrNull('revision') ?? 1,
      stateFrom: _dayOrNull(r.stringOrNull('state_from')),
      quotaPeriod: _period(product.stringOrNull('quota_period')),
      quota: product.intOrNull('quota'),
      billed: billed,
    );
  }

  final String id;

  /// The product's name and monthly price when it was opened.
  final String name;
  final int priceMinor;
  final String currency;
  final DateTime startDate;

  /// Its last day, once the business set one.
  final DateTime? endDate;
  final HeldSubscriptionState state;

  /// Raised by every change; a change names the one it was read at, and is refused over a newer one.
  final int revision;

  /// The day a pause or a cancellation takes effect; null while it is active.
  final DateTime? stateFrom;
  final SessionQuotaPeriod? quotaPeriod;
  final int? quota;

  /// The months billed (`YYYY-MM`).
  final Set<String> billed;

  /// The last day of the last month invoiced; null before the first.
  DateTime? get invoicedUntil {
    final last = billed.fold<String?>(null, (a, b) => a == null || b.compareTo(a) > 0 ? b : a);
    return last == null ? null : monthEndOf(_day('$last-01'));
  }

  /// Whether its last day is before [today].
  bool overOn(DateTime today) => endDate != null && endDate!.isBefore(today);

  /// Whether the month of [today] is invoiced and counts that day: begun, and not over.
  bool runsOn(DateTime today) =>
      billed.contains(billingMonth(today)) && !startDate.isAfter(today) && !overOn(today);

  /// The last day it would have if the business ended it on [today]: that of the last month invoiced. The month that runs
  /// counts as invoiced, since its invoice comes with the next night. Null when it has an end already.
  DateTime? lastDayIfEndedOn(DateTime today) {
    if (state == HeldSubscriptionState.cancelled || endDate != null) return null;
    final running = monthEndOf(startDate.isAfter(today) ? startDate : today);
    final invoiced = invoicedUntil;
    return invoiced != null && invoiced.isAfter(running) ? invoiced : running;
  }

  /// The last day it would have if its holder ended it on [today]: that of the month that runs, or of the first month when
  /// it has not begun. Null when it has an end already.
  DateTime? lastDayIfLeftOn(DateTime today) => state == HeldSubscriptionState.cancelled || endDate != null
      ? null
      : monthEndOf(startDate.isAfter(today) ? startDate : today);

  /// This subscription once it was ended with the last day [lastDay].
  HeldSubscription endedAfter(DateTime lastDay) => HeldSubscription(
    id: id,
    name: name,
    priceMinor: priceMinor,
    currency: currency,
    startDate: startDate,
    endDate: lastDay,
    state: HeldSubscriptionState.cancelled,
    stateFrom: DateTime(lastDay.year, lastDay.month, lastDay.day + 1),
    revision: revision + 1,
    quotaPeriod: quotaPeriod,
    quota: quota,
    billed: billed,
  );

  /// Whether billing takes the month starting on [month] (1079's rule): it is not over before the start, not after the
  /// end, and not on or after a pause or a cancellation.
  bool _bills(DateTime month) {
    final last = DateTime(month.year, month.month + 1, 0);
    if (last.isBefore(startDate)) return false;
    if (endDate case final end? when month.isAfter(end)) return false;
    if (state != HeldSubscriptionState.active && stateFrom != null && !stateFrom!.isAfter(month)) return false;
    return true;
  }

  /// The first day of the next month billing will take from the business's day [businessDay], or null when no month
  /// is left to bill (it ends, is paused or cancelled first). A month already billed is not taken again.
  DateTime? nextBilledMonth(DateTime businessDay) {
    final first = DateTime(businessDay.year, businessDay.month);
    final from = startDate.isAfter(first) ? DateTime(startDate.year, startDate.month) : first;
    // a month is billed once; two months ahead is the furthest billing can have run (its advance window)
    for (var i = 0; i < 3; i++) {
      final month = DateTime(from.year, from.month + i);
      if (billed.contains(billingMonth(month))) continue;
      return _bills(month) ? month : null;
    }
    return null;
  }
}

/// Everything a person holds in one business.
@immutable
class SessionHoldings {
  const SessionHoldings({this.entitlements = const [], this.subscriptions = const []});

  final List<HeldEntitlement> entitlements;
  final List<HeldSubscription> subscriptions;

  bool get isEmpty => entitlements.isEmpty && subscriptions.isEmpty;

  /// What is held on [today], the one that ends first first (an open end last).
  List<HeldEntitlement> heldOn(DateTime today) => [
    for (final e in entitlements)
      if (e.heldOn(today)) e,
  ]..sort(_byEnd);

  /// The subscriptions not over on [today], one that starts later among them.
  List<HeldSubscription> subscriptionsOn(DateTime today) => [
    for (final s in subscriptions)
      if (!s.overOn(today)) s,
  ];

  /// What is over on [today]: ended, used up or taken back, the latest first.
  List<HeldEntitlement> overOn(DateTime today) => [
    for (final e in entitlements)
      if (!e.heldOn(today)) e,
  ]..sort((a, b) => _byEnd(b, a));

  /// #3639 -- what its holder is told on [today] ends soon, as the server's job judges it with a lead time of
  /// [leadDays] (0 tells of nothing): current, its last day within [leadDays] days, and not going on after it. A later
  /// holding of the same product (its name and kind here), held or waiting for its payment and not used up, that ends
  /// after it or never renews it; so does a subscription of that name still running past its end.
  List<HeldEntitlement> endingSoonOn(DateTime today, int leadDays) => [
    for (final e in entitlements)
      if (leadDays > 0 && e.currentOn(today) && e.validUntil != null &&
          calendarDaysBetween(today, e.validUntil!) <= leadDays && !_renews(e))
        e,
  ]..sort(_byEnd);

  bool _renews(HeldEntitlement e) =>
      entitlements.any((o) => o.id != e.id && o.name == e.name && o.kind == e.kind &&
          (o.state == HeldState.active || o.state == HeldState.pending) && !o.usedUp &&
          (o.validUntil == null || o.validUntil!.isAfter(e.validUntil!))) ||
      subscriptions.any((s) => s.name == e.name && s.state == HeldSubscriptionState.active &&
          (s.endDate == null || s.endDate!.isAfter(e.validUntil!)));

  static int _byEnd(HeldEntitlement a, HeldEntitlement b) {
    final (x, y) = (a.validUntil, b.validUntil);
    if (x == null || y == null) return x == y ? a.validFrom.compareTo(b.validFrom) : (x == null ? 1 : -1);
    final c = x.compareTo(y);
    return c != 0 ? c : a.validFrom.compareTo(b.validFrom);
  }
}

/// Where a person's holdings are read. The Demo overrides it.
abstract interface class SessionHoldingsPort {
  /// What [memberId] holds in [workspaceId].
  Future<SessionHoldings> holdingsOf(String workspaceId, String memberId);
}

/// Where a person ends their own subscriptions. The Demo overrides it.
abstract interface class OwnSubscriptionsPort {
  /// Ends the caller's subscription [subscriptionId] and answers its last day; the same [requestId] is answered once.
  Future<DateTime?> end(String workspaceId, {required String requestId, required String subscriptionId});
}
