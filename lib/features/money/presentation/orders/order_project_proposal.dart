// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The project the order editor proposes: the only one running for the customer chosen, until the person decides.
import '../../domain/customer_order.dart';
import '../../domain/order_project_choice.dart';

/// What the editor of one order proposed, and whether it may still propose. A proposal is made once for each customer
/// chosen; the person's own choice of a type or a project, and a draft opened again, end it.
class OrderProjectProposal {
  /// The person chose, or the draft was saved before: nothing is proposed any more.
  bool _decided = false;

  /// The customer the last answer was for, and whether that answer is still to be given.
  String? _customer;
  bool _open = false;

  /// The project the order is for because it was proposed; null when none was, or the person chose since.
  String? get projectId => _projectId;
  String? _projectId;

  /// The person chose, or the order comes from a saved draft: what it says stays.
  void decided() {
    _decided = true;
    _projectId = null;
  }

  /// The draft was saved: a project read only now does not change what was saved for this customer.
  void saved() => _open = false;

  /// [header] with the proposal for [customer] (null: none chosen): the only one of [projects] running on [day]. The
  /// proposal for the customer before is taken away. While [projects] is null they are not read, and none is proposed.
  CustomerOrderHeader on(
    CustomerOrderHeader header, {
    required String? customer,
    required List<OrderProjectChoice>? projects,
    required DateTime day,
  }) {
    if (_decided) return header;
    var kept = header;
    if (customer != _customer) {
      _customer = customer;
      _open = customer != null;
      if (_projectId != null) kept = kept.withKind(OrderType.sales);
      _projectId = null;
    }
    if (!_open || customer == null || projects == null) return kept;
    _open = false;
    final only = onlyProjectRunning(projects, customerId: customer, day: day);
    if (only == null) return kept;
    _projectId = only.id;
    return kept.withKind(OrderType.project, projectId: only.id);
  }
}
