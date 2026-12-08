// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M1 -- the Demo person's own calendar, read from the Demo itself as me_calendar_v1 reads the server: in each
// house where the persona is an active member, their bookings (not a cancelled one); from a business that bills them
// through a grant they accepted and that stands (Kessler Conseil, for Lindner Beratung), the invoices they received on
// their issue and due days, with their amounts, and the reminders sent for them. Ordered by when, then kind, then id,
// one page at a time.
import '../../../features/me/domain/me_calendar.dart';
import '../demo_fixture.dart';
import '../demo_spaces.dart';
import 'fake_billing_access.dart';

class DemoMeCalendarRepository implements MeCalendarRepository {
  DemoMeCalendarRepository(this.fixture, this.grants);

  final DemoFixture fixture;
  final FakeBillingAccessRepository grants;

  String _name(String workspaceId) =>
      [
        for (final w in fixture.workspaces.workspaces)
          if (w.id == workspaceId) w.name,
      ].firstOrNull ??
      DemoSpaceKey.of(workspaceId).label;

  /// Whether the persona is an active member of the house [key].
  bool _memberOf(DemoSpaceKey key) {
    final mine = fixture.space(key).workspaces.myMember;
    return mine.userId == fixture.profiles.myUserId && mine.workspaceId == key.id && mine.status.name == 'active';
  }

  MeCalendarItem _item(MeCalendarKind kind, String id, String ws, DateTime at,
          {bool member = true, DateTime? until, String title = '', String state = '', int? amount, String? currency,
          String? number}) =>
      MeCalendarItem(
        kind: kind,
        id: id,
        businessId: ws,
        business: _name(ws),
        member: member,
        at: at,
        until: until,
        title: title,
        state: state,
        amountMinor: amount,
        currency: currency,
        number: number,
        key: '${kind.wire}:$id',
      );

  /// The persona's bookings in each house where it is an active member.
  Iterable<MeCalendarItem> _bookings(DateTime from, DateTime to) sync* {
    for (final key in DemoSpaceKey.values) {
      if (!_memberOf(key)) continue;
      final mine = fixture.space(key).workspaces.myMember;
      for (final r in fixture.spaceReservations.at(key).reservations) {
        if (r.memberId != mine.id || r.status.name == 'cancelled') continue;
        if (!r.startsAt.isBefore(to) || !r.endsAt.isAfter(from)) continue;
        yield _item(MeCalendarKind.booking, r.id, key.id, r.startsAt, until: r.endsAt, title: r.spaceLabel ?? '',
            state: r.status.name);
      }
    }
  }

  /// The documents the persona received from a business it is not a member of.
  Iterable<MeCalendarItem> _received(DateTime from, DateTime to) sync* {
    bool within(DateTime t) => !t.isBefore(from) && t.isBefore(to);
    for (final (:workspaceId, :subjectId) in grants.heldBy(fixture.profiles.myUserId)) {
      final key = DemoSpaceKey.of(workspaceId);
      // a business the persona is a member of shows its own dates, not as received
      if (_memberOf(key)) continue;
      final money = fixture.spaceMoney.at(key);
      for (final i in money.invoices) {
        if (i.memberId != subjectId || i.isVoided || i.number.isEmpty) continue;
        final due = i.dueOn;
        Iterable<(MeCalendarKind, DateTime)> dates() sync* {
          yield (MeCalendarKind.invoice, i.issuedAt);
          if (due != null) yield (MeCalendarKind.invoiceDue, due);
          for (final sent in money.invoiceReminders[i.id] ?? const <DateTime>[]) {
            yield (MeCalendarKind.reminder, sent);
          }
        }
        for (final (kind, at) in dates()) {
          if (!within(at)) continue;
          yield _item(kind, kind == MeCalendarKind.reminder ? '${i.id}@${at.toIso8601String()}' : i.id, workspaceId, at,
              member: false, title: i.title, amount: kind == MeCalendarKind.reminder ? null : i.totalCents,
              currency: i.currency, number: i.number);
        }
      }
    }
  }

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    final all = [..._bookings(from, to), ..._received(from, to)]
      ..sort((a, b) {
        final c = a.at.compareTo(b.at);
        return c != 0 ? c : a.key.compareTo(b.key);
      });
    final rest = [
      for (final i in all)
        if (after == null || i.at.isAfter(after.at) || (i.at == after.at && i.key.compareTo(after.key) > 0)) i,
    ];
    if (rest.length <= limit) return MeCalendarPage(rest);
    final page = rest.take(limit).toList();
    return MeCalendarPage(page, next: (at: page.last.at, key: page.last.key));
  }
}
