// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Where the bill of a charge is asked for. The Demo overrides the port.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/supabase_charge_bills.dart';
import '../domain/charge_bills.dart';
import 'credit_providers.dart' show moneyClientProvider;

export '../domain/charge_bills.dart';

/// Which bill takes a charge, on the server of the workspace.
final chargeBillPortProvider = Provider<ChargeBillPort>((ref) => SupabaseChargeBills(ref.watch(moneyClientProvider)));

/// The charges of a workspace that stand on no bill although their month is billed.
final chargesWithoutBillProvider = FutureProvider.autoDispose.family<List<LooseCharge>, String>(
  (ref, workspaceId) => ref.watch(chargeBillPortProvider).withoutBill(workspaceId),
  name: 'chargesWithoutBillProvider',
);

/// What a charge is asked for: the workspace, the person and the month 'yyyy-MM'.
typedef ChargeMonthAsked = ({String workspaceId, String memberId, String period});

/// The month whose bill takes a charge.
final chargeMonthProvider = FutureProvider.autoDispose.family<ChargeMonth, ChargeMonthAsked>(
  (ref, asked) => ref
      .watch(chargeBillPortProvider)
      .monthOf(asked.workspaceId, memberId: asked.memberId, period: asked.period),
  name: 'chargeMonthProvider',
);
