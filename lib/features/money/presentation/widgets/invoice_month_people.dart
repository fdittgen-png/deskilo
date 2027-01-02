// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whose month the month form can invoice: the members, and of who left whoever was there in the month shown.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/trace/trace_logger.dart';
import '../../domain/invoice_queries.dart' show LeftMonth;
import '../../domain/invoicing_wizard.dart' show remainingKindOf, remainingOfLeft;

/// Somebody the form offers; [wasMember] is set for who left.
typedef MonthPerson = ({String id, String name, ({DateTime? until})? wasMember});

/// The people of the month form. Who left is read for each month that is shown, once; whoever shows the people hears when
/// a read ends.
class InvoiceMonthPeople extends ChangeNotifier {
  InvoiceMonthPeople({required this.members, required this._read, this.openedFor, this.standing = const []});

  /// The members of today, offered for every month.
  final List<({String id, String name})> members;

  /// Reads who left and may be invoiced for a month.
  final Future<List<LeftMonth>> Function(String period) _read;

  /// Who the form was opened for, when they left: [MonthPerson.wasMember] holds their last day where it is known.
  final MonthPerson? openedFor;

  /// The invoices of the business, by which [kindOf] tells what of a month is still to invoice.
  final List<Invoice> standing;

  final Map<String, List<LeftMonth>> _months = {};
  final Set<String> _unread = {};
  final Set<String> _reading = {};

  /// Reads who left for [period], unless it is known. Never throws: see [unread].
  Future<void> load(String period) async {
    if (_months.containsKey(period)) return;
    _reading.add(period);
    try {
      _months[period] = await _read(period);
      _unread.remove(period);
    } on Object catch (e, st) {
      _unread.add(period);
      TraceLogger.instance.warn('money', 'month form: who left could not be read', error: e, stackTrace: st);
    }
    _reading.remove(period);
    notifyListeners();
  }

  /// Whether the month of [id] waits for who left: they are no member, and [period] is being read.
  bool waits(String? id, String period) => id != null && !isMember(id) && _reading.contains(period);

  /// Whether nobody could say who left and may be invoiced for [period].
  bool unread(String period) => _unread.contains(period);

  /// Whether [id] is a member of today.
  bool isMember(String? id) => members.any((m) => m.id == id);

  /// Who is offered for [period]: the members, who may be invoiced for it although they left, and who left later than
  /// that but has nothing in it, for whom the preview says so.
  List<MonthPerson> offered(String period) {
    final gone = <String, MonthPerson>{};
    void add(MonthPerson person) {
      if (!isMember(person.id)) gone.putIfAbsent(person.id, () => person);
    }

    _months[period]?.map(_personOf).forEach(add);
    if (!unread(period)) _known.where((p) => _thereUntil(p, period)).forEach(add);
    return [for (final m in members) (id: m.id, name: m.name, wasMember: null), ...gone.values];
  }

  /// Until when [id], whom [period] does not offer, was a member; null for everybody else, and while who left is not
  /// read: nobody is told that their time is over on a guess.
  ({DateTime? until})? goneBefore(String? id, String period) {
    if (id == null || !_months.containsKey(period) || offered(period).any((p) => p.id == id)) return null;
    final known = _known.where((p) => p.id == id);
    return (known.where((p) => p.wasMember?.until != null).firstOrNull ?? known.firstOrNull)?.wasMember;
  }

  /// What of [period] is still to invoice for [id]: the whole month, or the part no invoice holds; null when nothing is
  /// left. A [correction] takes the place of an invoice, so the invoices that stand do not count for it.
  InvoiceKind? kindOf(String? id, String period, {bool correction = false}) => id == null || correction
      ? _allowed(id, period)
      : remainingOfLeft(remainingKindOf(standing, id, period), _allowed(id, period));

  /// What of [period] may be invoiced for [id]: the use alone where the fee may not be, the whole month for everybody else.
  InvoiceKind _allowed(String? id, String period) =>
      _months[period]?.where((l) => l.memberId == id && !isMember(id)).firstOrNull?.kind ?? InvoiceKind.full;

  /// Everybody a read or the opening of the form named as somebody who left.
  Iterable<MonthPerson> get _known => [..._months.values.expand((m) => m).map(_personOf), ?openedFor];

  static MonthPerson _personOf(LeftMonth l) => (id: l.memberId, name: l.name, wasMember: (until: l.until));

  /// Whether the last day of [person] is known and lies in [period] or after it.
  static bool _thereUntil(MonthPerson person, String period) {
    final until = person.wasMember?.until;
    return until != null && yearMonth(until.year, until.month).compareTo(period) >= 0;
  }
}
