// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Leipzig house's till is a German till, so each sale is signed by the TSE (#4614: and the change paid into
// its drawer, as a transfer). Its book opens with a mug
// signed by the Demo TSE, the mug taken back (#4611: the return signed like a sale; its money given back once a
// second person approved it), and a second one sold while the TSE
// was out of reach: final with its outage, as AEAO zu § 146a Nr. 1.14 asks, and the receipt prints it.
import 'dart:async';

import '../../trace/trace_logger.dart';
import '../demo_space_ids.dart';
import 'demo_till.dart';
import 'demo_till_second_person.dart' show seedDemoApprovedRefund;

/// The Leipzig till's day: one sale signed and taken back, one sold during an outage; the TSE then back. [till] carries
/// the TSE.
DemoTill seedDemoTseCounter(DemoTill till) {
  final tse = till.tse;
  if (tse == null) return till;
  Future<String> sell(String id) => till.sellForCash(
    demoSecondSpaceId,
    'tse-day-$id',
    itemId: 'demo-item-mugs',
    name: 'Mug',
  );

  unawaited(() async {
    try {
      await till.drawer?.seedSignedFloat(
        demoSecondSpaceId,
      ); // #4614 -- the change paid in, signed first
      final signed = await sell('signed');
      await till.takeBackWhole(
        demoSecondSpaceId,
        'tse-day-return',
        signed,
        reason: 'returned',
      );
      // Jonas may give money back here beside Ada
      await seedDemoApprovedRefund(till, demoSecondSpaceId, approvedBy: 'Jonas Becker');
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
