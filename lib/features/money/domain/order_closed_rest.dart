// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The closed rest of an order: what was ordered and never came, or was no
// longer wanted, buying and selling.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// How much of an order had come when its rest was closed, and how much was ordered.
typedef RestCount = ({ExactQuantity done, ExactQuantity ordered});

/// The sum over [lines] of what was done and ordered; null when they are counted in several units, whose sum says
/// nothing.
RestCount? restCountOf(Iterable<({String unit, ExactQuantity done, ExactQuantity ordered})> lines) {
  if (lines.map((l) => l.unit).toSet().length != 1) return null;
  return lines.fold<RestCount>(
    (done: ExactQuantity.zero, ordered: ExactQuantity.zero),
    (sum, l) => (done: sum.done + l.done, ordered: sum.ordered + l.ordered),
  );
}

/// Why the rest of an order is not closed, by the words the server sends with its refusal.
abstract final class RestRefusalWords {
  static const noReason = 'no_reason';
  static const stale = 'stale';
  static const unknown = 'unknown';
  static const closed = 'closed';
  static const nothingLeft = 'nothing_left';
  static const nothingReceived = 'nothing_received';
  static const nothingDelivered = 'nothing_delivered';
  static const cancelled = 'cancelled';
  static const invoiced = 'invoiced';

  /// More was paid in advance than the delivered goods cost; the difference follows, in minor units.
  static const advance = 'advance';
}

/// The closed rest of a sales order, as the order's reader answers it.
class OrderClosedRest {
  const OrderClosedRest({required this.reason, this.count});

  /// Reads `closed` of an order; null while its rest is open.
  static OrderClosedRest? fromJson(JsonReader? r) {
    if (r == null) return null;
    final done = r.stringOrNull('delivered');
    final ordered = r.stringOrNull('ordered');
    return OrderClosedRest(
      reason: r.stringOr('reason'),
      count: done == null || ordered == null
          ? null
          : (done: ExactQuantity.parse(done), ordered: ExactQuantity.parse(ordered)),
    );
  }

  /// Why it was closed, as the issuer wrote it.
  final String reason;

  /// What was delivered of what was ordered; null when the lines are counted in several units.
  final RestCount? count;
}

/// Closes what is left to deliver of a sales order.
abstract interface class OrderRestCloser {
  /// Closes the rest of [orderId], read at [revision], with [reason]; the same [requestId] closes it once. From then on
  /// the order holds what was delivered, which is what its invoice takes.
  Future<void> closeRest(
    String workspaceId,
    String orderId, {
    required int revision,
    required String reason,
    required String requestId,
  });
}
