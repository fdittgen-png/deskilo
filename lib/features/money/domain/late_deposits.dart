// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- money that arrived for an appointment's deposit after its hold lapsed (the session expired, the deposit
// invoice credited): the person's credit, never a booking again. Whoever manages the billing settles it as refunded or
// kept as credit (session_deposit_reconcile_v1); nothing is refunded by the app. The server keeps every amount.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// How the late money of a deposit stands.
enum LateDepositState {
  open('open'),
  refunded('refunded'),
  keptAsCredit('kept_as_credit'),
  unknown('');

  const LateDepositState(this.wire);

  final String wire;

  static LateDepositState of(String? wire) =>
      values.where((s) => s != unknown && s.wire == wire).firstOrNull ?? unknown;
}

/// One lapsed deposit that money arrived for.
@immutable
class LateDeposit {
  const LateDeposit({
    required this.depositId,
    required this.memberName,
    required this.serviceName,
    required this.startsAt,
    required this.number,
    required this.depositMinor,
    required this.lateMinor,
    required this.currency,
    required this.state,
  });

  factory LateDeposit.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'late_deposit');
    return LateDeposit(
      depositId: r.string('deposit_id'),
      memberName: r.stringOr('member_name'),
      serviceName: r.stringOr('service_name'),
      startsAt: r.dateTime('starts_at'),
      number: r.stringOr('number'),
      depositMinor: r.intOrNull('amount_minor') ?? 0,
      lateMinor: r.intOrNull('late_minor') ?? 0,
      currency: r.stringOr('currency'),
      state: LateDepositState.of(r.stringOrNull('state')),
    );
  }

  final String depositId;
  final String memberName;
  final String serviceName;

  /// When the appointment would have been.
  final DateTime startsAt;

  /// The deposit invoice's number.
  final String number;
  final int depositMinor;

  /// What arrived after the hold lapsed, in [currency].
  final int lateMinor;
  final String currency;
  final LateDepositState state;
}

/// How whoever manages the billing settles late money.
enum LateDepositOutcome {
  refunded('refunded'),
  keptAsCredit('kept_as_credit');

  const LateDepositOutcome(this.wire);

  final String wire;
}

/// Where the late deposits are read and settled: the server, or the Demo.
abstract interface class LateDepositPort {
  /// The lapsed deposits of [workspaceId] that money arrived for, the open ones first.
  Future<List<LateDeposit>> list(String workspaceId);

  /// Settles the late money of [depositId] as [outcome]; the same outcome again answers the same.
  Future<void> settle(String workspaceId, {required String depositId, required LateDepositOutcome outcome});
}
