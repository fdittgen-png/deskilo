// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A charge taken after the bill of its month: the month whose bill takes it, and the charges that stand on no bill
// although their month is billed. The server answers both; the app works out neither from its own list of bills.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

/// The month a charge is asked for, and the month whose bill will take it; both 'yyyy-MM'.
class ChargeMonth {
  const ChargeMonth({required this.period, required this.billPeriod});

  /// Reads the answer of member_charge_month_v1.
  factory ChargeMonth.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'member_charge_month');
    return ChargeMonth(period: r.string('period'), billPeriod: r.string('bill_period'));
  }

  final String period;
  final String billPeriod;

  /// Whether the month asked for is billed already, so that a later bill takes the charge.
  bool get goesOn => billPeriod != period;
}

/// Why a charge stands in the list, and whether it can go onto the next bill.
enum LooseChargeState {
  /// Booked after the bill of its month: surely on none.
  ready('ready'),

  /// Booked before a bill that has no line for it: a person looks at that bill first.
  check('check'),

  /// No later bill comes for this person: only a correction of the last one takes it.
  left('left'),

  /// The books of its day are closed.
  closed('closed'),

  /// A state this app does not know: shown as to be checked, without an action.
  unknown('');

  const LooseChargeState(this.wire);

  final String wire;

  /// The state the server calls [wire].
  static LooseChargeState of(String wire) => values.firstWhere((s) => s.wire == wire, orElse: () => unknown);

  /// Whether the action may put such a charge onto the next bill.
  bool get canMove => this == ready || this == check;
}

/// One accepted charge that stands on no bill.
class LooseCharge {
  const LooseCharge({
    required this.id,
    required this.memberId,
    required this.member,
    required this.day,
    required this.what,
    required this.amountCents,
    required this.period,
    required this.toPeriod,
    required this.state,
  });

  /// Reads one row of charges_without_bill_v1.
  factory LooseCharge.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'charge_without_bill');
    return LooseCharge(
      id: r.string('charge_id'),
      memberId: r.string('member_id'),
      member: r.stringOr('member'),
      day: r.dateTime('day'),
      what: r.stringOr('what'),
      amountCents: r.integer('amount_cents'),
      period: r.string('period'),
      toPeriod: r.string('to_period'),
      state: LooseChargeState.of(r.string('state')),
    );
  }

  final String id;
  final String memberId;
  final String member;

  /// The day of the service itself, which stays on whichever bill takes it.
  final DateTime day;
  final String what;
  final int amountCents;

  /// The month it is booked in, and the month whose bill would take it.
  final String period;
  final String toPeriod;
  final LooseChargeState state;
}

/// Asks which bill takes a charge, and puts what stands on none onto the next one.
abstract interface class ChargeBillPort {
  /// The month whose bill takes a charge of [memberId] for [period].
  Future<ChargeMonth> monthOf(String workspaceId, {required String memberId, required String period});

  /// The accepted charges that stand on no bill, the oldest day first; for whoever may issue bills.
  Future<List<LooseCharge>> withoutBill(String workspaceId);

  /// Puts [chargeIds] onto the next bill of their person, once per [requestId]; answers how many were moved.
  Future<int> toNextBill(String workspaceId, {required String requestId, required List<String> chargeIds});
}
