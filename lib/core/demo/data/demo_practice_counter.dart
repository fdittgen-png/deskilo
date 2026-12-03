// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Berlin practice sells care products at its desk: a German till, so each sale is signed by the TSE. The
// Demo practice's book opens with a hand cream signed by the Demo TSE, and a second one sold while the TSE was out of
// reach: final with its outage, as AEAO zu § 146a Nr. 1.14 asks, and the receipt prints it.
import 'dart:async';

import 'package:deskilo/features/money/domain/counter_till.dart'
    show TillTender;
import 'package:deskilo/features/money/domain/till_line.dart';

import '../../trace/trace_logger.dart';
import '../demo_space_ids.dart';
import 'demo_till.dart';

const _cream = TillLine(
  itemId: 'demo-item-hand-cream',
  name: 'Handcreme',
  quantity: '1',
  unit: 'pc',
);

/// The practice's counter day: one sale signed, one sold during an outage; the TSE then back. [till] carries the TSE.
DemoTill seedDemoPracticeCounter(DemoTill till) {
  final tse = till.tse;
  if (tse == null) return till;
  Future<void> sell(String id) async {
    final draft = await till.draft(
      demoPracticeSpaceId,
      requestId: 'practice-$id',
      lines: const [_cream],
    );
    await till.finalize(
      demoPracticeSpaceId,
      requestId: 'practice-$id-paid',
      receiptId: draft.receiptId,
      expectedRevision: draft.revision,
      tenders: [TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor)],
    );
  }

  unawaited(() async {
    try {
      await sell('signed');
      tse.out = true;
      await sell('outage');
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'demo',
        'the practice counter was not seeded',
        error: e,
        stackTrace: st,
      );
    } finally {
      tse.out = false;
    }
  }());
  return till;
}
