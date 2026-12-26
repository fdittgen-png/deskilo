// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A project an order may be for, as the order editor offers it, and the one it proposes for a customer.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

/// A project of the business's project book, as an order names it.
class OrderProjectChoice {
  const OrderProjectChoice({
    required this.id,
    required this.title,
    required this.starts,
    this.customerId,
    this.ends,
    this.closed = false,
  });

  final String id;
  final String title;

  /// The customer the project is done for; null when the book names none.
  final String? customerId;

  /// Its first day and its last, included, as `yyyy-mm-dd`; no last day while its end is open.
  final String starts;
  final String? ends;

  /// It takes no new work: an order that names it keeps it, and no other order is offered it.
  final bool closed;

  /// Whether the project is running on [day]: begun, not over and not closed.
  bool runsOn(DateTime day) {
    final date = isoDay(day);
    return !closed && starts.compareTo(date) <= 0 && (ends == null || ends!.compareTo(date) >= 0);
  }
}

/// The project running for [customerId] on [day] when there is exactly one in [projects]; null when none runs, or several,
/// between which only the person can choose.
OrderProjectChoice? onlyProjectRunning(List<OrderProjectChoice> projects, {required String customerId, required DateTime day}) {
  final running = [for (final p in projects) if (p.customerId == customerId && p.runsOn(day)) p];
  return running.length == 1 ? running.single : null;
}
