// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Leipzig house's till is a German till, so each sale is signed by the TSE. Its book opens with a mug
// signed by the Demo TSE, and a second one sold while the TSE was out of reach: final with its outage, as AEAO zu § 146a
// Nr. 1.14 asks, and the receipt prints it.
import 'dart:async';

import 'package:deskilo/features/money/domain/counter_till.dart'
    show TillTender;
import 'package:deskilo/features/money/domain/till_line.dart';

import '../../trace/trace_logger.dart';
import '../demo_space_ids.dart';
import 'demo_till.dart';

const _mug = TillLine(
  itemId: 'demo-item-mugs',
  name: 'Mug',
  quantity: '1',
  unit: 'pc',
);

/// The Leipzig till's day: one sale signed, one sold during an outage; the TSE then back. [till] carries the TSE.
DemoTill seedDemoTseCounter(DemoTill till) {
  final tse = till.tse;
  if (tse == null) return till;
  Future<void> sell(String id) async {
    final draft = await till.draft(
      demoSecondSpaceId,
      requestId: 'tse-day-$id',
      lines: const [_mug],
    );
    await till.finalize(
      demoSecondSpaceId,
      requestId: 'tse-day-$id-paid',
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
        'the Leipzig till was not seeded',
        error: e,
        stackTrace: st,
      );
    } finally {
      tse.out = false;
    }
  }());
  return till;
}
