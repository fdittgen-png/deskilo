// SPDX-License-Identifier: AGPL-3.0-or-later
// Refusals that the commands of an order and those of its deposits share.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../domain/customer_order.dart';

/// The refusal that names the unpaid deposit invoice of an order: its number and what is open, from the server's [facts].
OrderRefusal unpaidDepositRefusal(JsonReader? facts) => OrderRefusal(
  OrderRefusalKind.depositUnpaid,
  missing: [facts?.stringOrNull('number') ?? '', '${facts?.intOrNull('due_minor') ?? 0}'],
);
