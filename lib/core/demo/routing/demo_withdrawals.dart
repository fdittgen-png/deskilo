// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo sells no pass online: nobody has a purchase to withdraw from and no business has a notice.
import 'demo_routing_features.dart';

/// The Demo's [WithdrawalPort]: empty lists, and nothing to send or settle.
class DemoWithdrawals implements WithdrawalPort {
  const DemoWithdrawals();

  @override
  Future<List<BoughtPass>> passes(String? workspace) async => const [];

  @override
  Future<List<WithdrawalNotice>> notices(String workspace) async => const [];

  @override
  Future<WithdrawalNotice> send(String workspace,
          {required String requestId, required String purchase, String statement = ''}) =>
      throw StateError('the Demo holds no purchased pass');

  @override
  Future<void> settle(String workspace, {required String notice, required WithdrawalAction action, String note = ''}) =>
      throw StateError('the Demo holds no notice');
}
