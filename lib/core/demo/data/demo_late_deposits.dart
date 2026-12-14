// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3637 -- the Demo's deposits paid after their hold ended, as 1183 lists and settles them: the reference business
// has one, a massage whose deposit arrived once the time had been freed, open until whoever manages the billing says
// whether it was refunded or is kept as credit. Settling it again the same way answers the same.
import '../../../features/sessions/domain/late_deposits.dart';
import '../demo_clock.dart' show demoAt, demoDateOf;
import '../demo_space_ids.dart';
import 'demo_money.dart';

class DemoLateDeposits implements LateDepositPort {
  DemoLateDeposits(DateTime now) {
    final day = demoDateOf(now);
    _rows.add(LateDeposit(
      depositId: 'demo-late-deposit-1',
      memberName: 'Chiara Rossi',
      serviceName: demoStudioMassage.name,
      startsAt: demoAt(day.year, day.month, day.day - 2, 11),
      number: 'F-ACPT-0001',
      depositMinor: 1500,
      lateMinor: 1500,
      currency: 'EUR',
      state: LateDepositState.open,
    ));
  }

  /// One per Demo business, on its money's clock.
  static DemoLateDeposits of(DemoMoney money) => _byMoney[money] ??= DemoLateDeposits(money.clock());

  static final _byMoney = Expando<DemoLateDeposits>('demo late deposits');

  final List<LateDeposit> _rows = [];

  @override
  Future<List<LateDeposit>> list(String workspaceId) async => [
    if (workspaceId == demoFirstSpaceId)
      for (final r in _rows) if (r.state == LateDepositState.open) r,
    if (workspaceId == demoFirstSpaceId)
      for (final r in _rows) if (r.state != LateDepositState.open) r,
  ];

  @override
  Future<void> settle(String workspaceId, {required String depositId, required LateDepositOutcome outcome}) async {
    final i = _rows.indexWhere((r) => r.depositId == depositId);
    if (i < 0 || _rows[i].state != LateDepositState.open) return;
    final r = _rows[i];
    _rows[i] = LateDeposit(
      depositId: r.depositId,
      memberName: r.memberName,
      serviceName: r.serviceName,
      startsAt: r.startsAt,
      number: r.number,
      depositMinor: r.depositMinor,
      lateMinor: r.lateMinor,
      currency: r.currency,
      state: outcome == LateDepositOutcome.refunded ? LateDepositState.refunded : LateDepositState.keptAsCredit,
    );
  }
}
