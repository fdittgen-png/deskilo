// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which months a person of a Demo business was a member in, and which of them may be invoiced: the rules of the server
// (member_there_in_month, member_gone_in_month, member_paused_on, member_billable_in, members_left_since), read from the
// days the Demo keeps of its members.
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/member_term_change.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceKind;

import 'fake_member_terms.dart';

/// Somebody who left and may still be invoiced for a month: their name, their last day and the part of the month.
typedef DemoLeftMonth = ({String memberId, String name, DateTime until, InvoiceKind kind});

/// The months of the people of one Demo business.
class DemoMemberMonths {
  /// Over the members of [_members] and the days it keeps of them.
  const DemoMemberMonths(this._members);

  final FakeMemberTerms _members;

  /// The day in the calendar of the business, as the Demo's own changes are dated.
  DateTime get _today => _members.termToday;

  /// Whoever [memberId] names among the members; null for anybody else.
  Member? _of(String memberId) =>
      [_members.myMember, ..._members.otherMembers].where((m) => m.id == memberId).firstOrNull;

  /// Whether somebody of this [status] is a member today, active or in a pause.
  static bool _in(MemberStatus status) => status == MemberStatus.active || status == MemberStatus.paused;

  /// The first day of the month [period] (YYYY-MM).
  static DateTime _firstOf(String period) => DateTime.parse('$period-01');

  /// The first day of the month after the one [first] begins.
  static DateTime _next(DateTime first) => DateTime(first.year, first.month + 1);

  /// Whether [memberId] was a member on at least one day of the month that begins on [first]: a change in the month says so
  /// itself, otherwise the state they were in when it began. The day of leaving is the last day they were there; where no
  /// day of leaving was kept the answer is no.
  bool thereIn(String memberId, DateTime first) {
    final member = _of(memberId);
    final joined = member?.joinedAt;
    if (member == null || (joined != null && !joined.isBefore(_next(first)))) return false;
    final days = _members.statusDaysOf(memberId);
    if (days.any((d) => !d.day.isBefore(first) && d.day.isBefore(_next(first)) && (_in(d.from) || _in(d.to)))) return true;
    final before = days.where((d) => d.day.isBefore(first)).lastOrNull?.to;
    final after = days.where((d) => !d.day.isBefore(first)).firstOrNull?.from;
    return _in(before ?? after ?? member.status);
  }

  /// Whether the month that begins on [first] began after [memberId]'s last day, by a leaving whose day is known.
  bool goneIn(String memberId, DateTime first) =>
      _leavings(memberId).any((d) => d.day.isBefore(first)) && !thereIn(memberId, first);

  /// Whether [memberId] was in a pause on [day]. For somebody who left, the leaving itself and a wish to come back asked on
  /// that day do not hide the pause they left from.
  bool pausedOn(String memberId, DateTime day) {
    final status = _of(memberId)?.status;
    if (status == null) return false;
    final days = _members.statusDaysOf(memberId);
    final changes = [
      for (final d in days)
        if (_in(status) || d.day != day || _in(d.to)) (day: d.day, to: d.to.name),
      // a pause planned for a day holds from that day on, unless the person left before it
      for (final c in _members.memberTermChanges)
        if (c.memberId == memberId && c.kind == MemberTermKind.status && c.state == MemberTermState.scheduled && _in(status))
          (day: c.dueOn, to: c.toStatus ?? ''),
    ].where((c) => !c.day.isAfter(day)).toList();
    if (changes.isNotEmpty) {
      return changes.reduce((last, c) => c.day.isBefore(last.day) ? last : c).to == MemberStatus.paused.name;
    }
    if (day.isBefore(DateTime(_today.year, _today.month))) return false;
    return (days.where((d) => d.day.isAfter(day)).firstOrNull?.from ?? status) == MemberStatus.paused;
  }

  /// Whether an invoice of [kind] for [period] may be written for [memberId]: for a member as ever, for somebody who left, or
  /// left and asks to come back, a month they were there in. The fee needs a first day of the month without a pause.
  bool billableIn(String memberId, String period, InvoiceKind kind) {
    final member = _of(memberId);
    if (member == null) return false;
    final first = _firstOf(period);
    if (!_in(member.status) && !thereIn(memberId, first)) return false;
    return kind == InvoiceKind.usage || !pausedOn(memberId, first);
  }

  /// Whether [memberId] left and owes no fee for [period]: it began after their last day, or in a pause.
  bool withoutFee(String memberId, String period) {
    final member = _of(memberId);
    if (member == null || _in(member.status)) return false;
    return goneIn(memberId, _firstOf(period)) || pausedOn(memberId, _firstOf(period));
  }

  /// Whoever left since the month [period] began and may be invoiced for it, in the order of their ids, each with their name,
  /// their last day and the part of the month that may be invoiced.
  List<DemoLeftMonth> leftIn(String period) => [
    for (final m in [_members.myMember, ..._members.otherMembers]..sort((a, b) => a.id.compareTo(b.id)))
      if (!_in(m.status) && !m.isKiosk && billableIn(m.id, period, InvoiceKind.usage))
        if (_leavings(m.id).lastOrNull?.day case final until? when !until.isBefore(_firstOf(period)))
          (
            memberId: m.id,
            name: _members.nameOf(m.id),
            until: until,
            kind: billableIn(m.id, period, InvoiceKind.subscription) ? InvoiceKind.full : InvoiceKind.usage,
          ),
  ];

  /// The days [memberId]'s membership ended, the last one last.
  Iterable<DemoStatusDay> _leavings(String memberId) =>
      _members.statusDaysOf(memberId).where((d) => d.to == MemberStatus.exited && _in(d.from));
}
