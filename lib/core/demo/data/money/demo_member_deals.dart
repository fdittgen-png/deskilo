// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which deal holds for a month in the Demo, as the server's `member_deal_in` answers it. Every reader of a deal in the Demo
// asks here: the statement, the prices of services and packages, the prices of a document's lines and the terms' card.
import 'package:deskilo/features/money/domain/price_negotiation.dart';

import '../demo_money.dart';

/// The first day of the month of [day].
DateTime _monthOf(DateTime day) => DateTime(day.year, day.month);

/// The confirmed deals of [memberId] in [m], in the order they were decided.
List<NegotiationDeal> demoDecidedDeals(DemoMoney m, String memberId) =>
    m.decidedDeals[memberId] ?? [?m.negotiations[memberId]?.active];

/// The deal of [memberId] that holds for the month of [day]: the one decided last among those that had begun by the first
/// day of that month; null when none had.
NegotiationDeal? demoDealIn(DemoMoney m, String memberId, DateTime day) => demoDecidedDeals(m, memberId)
    .where((d) => !DateTime(d.validFrom.year, d.validFrom.month, d.validFrom.day).isAfter(_monthOf(day)))
    .lastOrNull;

/// The next deal of [memberId] to begin after the month of [day]; one that a later decision replaced never begins.
NegotiationDeal? demoNextDeal(DemoMoney m, String memberId, DateTime day) {
  final later = [
    for (final d in demoDecidedDeals(m, memberId))
      if (DateTime(d.validFrom.year, d.validFrom.month, d.validFrom.day).isAfter(_monthOf(day)) &&
          identical(demoDealIn(m, memberId, DateTime(d.validFrom.year, d.validFrom.month + 1, d.validFrom.day == 1 ? 0 : 1)), d))
        d,
  ]..sort((a, b) => a.validFrom.compareTo(b.validFrom));
  return later.firstOrNull;
}
