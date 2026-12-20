// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The story of each Demo order -- created, amended, confirmed, delivered,
// invoiced, cancelled -- as the in-memory order repository tells it, read
// back through the reader the real history uses so the Demo cannot drift from
// the server's shape. The Demo knows no member behind an action, so its events
// name nobody.
import '../../../features/money/domain/customer_order.dart';

/// The events of the Demo's orders, in the order they happened. The Demo order
/// repository notes one at each command and answers `history` from it.
class DemoOrderStory {
  DemoOrderStory(this._clock);

  final DateTime Function() _clock;
  final Map<String, List<Map<String, Object?>>> _byOrder = {};

  /// Notes that [kind] happened to [orderId] now, with what that kind carries.
  void note(String orderId, OrderEventKind kind, {int? revision, String? reason, String? invoiceNumber}) {
    _byOrder.putIfAbsent(orderId, () => []).add({
      'kind': kind.name,
      'at': _clock().toUtc().toIso8601String(),
      'revision': ?revision,
      'reason': ?reason,
      'invoice_number': ?invoiceNumber,
    });
  }

  /// The events of [orderId], oldest first; none for an order this story never saw.
  List<OrderEvent> of(String orderId) => [for (final e in _byOrder[orderId] ?? const []) OrderEvent.fromJson(e)];
}
