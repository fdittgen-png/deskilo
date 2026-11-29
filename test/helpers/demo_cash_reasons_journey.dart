// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4514 -- the cash reasons journey: the owner adds a reason of the business's own for paid-outs; the till offers it
// for a paid-out and not for a paid-in, and records a paid-out with it; once archived it is offered no more and refused.
// Shared by the scenario checklist.
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';

/// True when the Demo's drawer answers the journey as the server does.
Future<bool> cashReasonsJourney() async {
  final drawer = DemoTillDrawer();
  const ws = 'demo';
  final own = await drawer.saveCashReason(
    ws,
    name: 'Window cleaner',
    processes: const {CashReasonProcess.paidOut},
  );
  final reasons = await drawer.cashReasons(ws);
  final forOut = cashReasonsFor(
    reasons,
    CashReasonProcess.paidOut,
  ).map((r) => r.code);
  final forIn = cashReasonsFor(
    reasons,
    CashReasonProcess.paidIn,
  ).map((r) => r.code);
  if (!forOut.contains(own.code) || forIn.contains(own.code)) return false;
  final open = await drawer.openSession(
    ws,
    requestId: 'cr-open',
    tillId: 'demo-till-front',
    floatMinor: 10000,
  );
  await drawer.cashEntry(
    ws,
    requestId: 'cr-1',
    sessionId: open.sessionId,
    entry: DrawerEntry(kind: 'paid_out', amountMinor: 500, reason: own.code),
  );
  await drawer.saveCashReason(
    ws,
    code: own.code,
    name: own.name!,
    processes: own.processes,
    archived: true,
  );
  final still = cashReasonsFor(await drawer.cashReasons(ws), CashReasonProcess.paidOut);
  if (still.any((r) => r.code == own.code)) return false;
  try {
    await drawer.cashEntry(
      ws,
      requestId: 'cr-2',
      sessionId: open.sessionId,
      entry: DrawerEntry(kind: 'paid_out', amountMinor: 500, reason: own.code),
    );
    return false;
  } on Object catch (_) {
    return true; // an archived reason is refused (DKL13 reason_unknown)
  }
}
