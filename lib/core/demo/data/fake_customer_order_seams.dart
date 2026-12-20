// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's order repository and the Demo's quotes tell each other: an
// order as its quote names it, and what an order takes from its accepted quote.
import '../../../features/money/domain/customer_order.dart';

/// #4623 SO2 -- the order of a quote as the quote names it: its id, its number and its state.
typedef DemoOrderOfQuote = ({String id, String? reference, String status});

/// #4623 SO2 -- what an order takes from its accepted quote.
typedef DemoQuoteForOrder = ({
  String subjectId,
  String? reference,
  List<StandaloneLine> lines,
  String customerReference,
  String notes,
  String? termsProfileId,
});
