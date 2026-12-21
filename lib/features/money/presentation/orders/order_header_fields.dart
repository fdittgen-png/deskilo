// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of an order's header that live in the revision's header store:
// one list, drawn by the order editor under the document's own fields, so a
// later header field is one entry here and one key on the server, not a new
// layout. The first is the order's kind: a sales, return, project or retail
// order, with the order a return order takes goods back from and the project a
// project order is for. The server keeps the kind on the order and decides its
// rules; the field offers what the server would accept and says nothing of
// what a return may take back, which the server answers when the draft is saved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/customer_order.dart';
import '../../providers/customer_order_providers.dart';
import '../screens/money_view_data.dart';
import 'order_text.dart';

/// What a header field may need beside the header: the business, the customer
/// chosen (null before one is), the order being edited (null for a new one) and
/// whether the order's kind is fixed (it is from the first confirmation on).
typedef OrderHeaderScope = ({String workspaceId, String? subjectId, String? orderId, bool typeFixed});

/// One field of the order's header store, as the editor draws it. A field reads
/// its key from the header and hands back the header with its new value.
abstract interface class _OrderHeaderField {
  /// The field for [header]: [onChanged] takes the header with this field's
  /// new value; while [locked] (a save is running) it takes no input.
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  });
}

/// The header fields the editor offers, in the order it draws them; a field is
/// a class of this file implementing [_OrderHeaderField].
const List<_OrderHeaderField> _fields = [_OrderTypeField()];

/// The header store's fields of the draft being edited, one under the other.
class OrderHeaderFields extends StatelessWidget {
  const OrderHeaderFields({
    super.key,
    required this.header,
    required this.onChanged,
    required this.locked,
    required this.scope,
  });

  final CustomerOrderHeader header;
  final ValueChanged<CustomerOrderHeader> onChanged;
  final bool locked;

  /// The business, the customer and the order the fields are of.
  final OrderHeaderScope scope;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final field in _fields)
        // recorder-key-exempt: each field draws its own control, keyed by the field
        field.build(context, header: header, onChanged: onChanged, locked: locked, scope: scope),
    ],
  );
}

/// The order's kind, and what a return or a project order names.
class _OrderTypeField implements _OrderHeaderField {
  const _OrderTypeField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) =>
      // recorder-key-exempt: hands the callback on; the controls inside carry their keys
      _OrderTypeInputs(header: header, onChanged: onChanged, locked: locked, scope: scope);
}

/// The kind picker, then the order returned (a return order) or the project (a
/// project order). The project order is offered only while the project book is
/// available, as its pages are (standalone invoicing on); an order that is one
/// already keeps it shown. Once the order was confirmed nothing here changes.
class _OrderTypeInputs extends ConsumerWidget {
  const _OrderTypeInputs({required this.header, required this.onChanged, required this.locked, required this.scope});

  final CustomerOrderHeader header;
  final ValueChanged<CustomerOrderHeader> onChanged;
  final bool locked;
  final OrderHeaderScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final projectBook = MoneyViewData.gates(ref).projectBookOn;
    final type = header.type;
    final open = !locked && !scope.typeFixed;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppSpacing.md,
        children: [
          AppDropdownField<OrderType>(
            key: const ValueKey('order-type'),
            label: l10n.orderTypeField,
            value: type,
            items: [
              for (final t in OrderType.values)
                if (t != OrderType.project || projectBook || type == OrderType.project) (t, orderTypeLabel(l10n, t)),
            ],
            itemKey: (t) => ValueKey('order-type-${t.wire}'),
            helper: scope.typeFixed ? l10n.orderTypeFixedHelper : null,
            // the kind is sent whole: what the new kind does not name is dropped with the old one
            onChanged: open
                ? (t) {
                    if (t != null && t != type) onChanged(header.withKind(t));
                  }
                : null,
          ),
          if (type == OrderType.returnOrder)
            // recorder-key-exempt: hands the callback on to its keyed field
            _ReturnedOrderPicker(header: header, onChanged: open ? onChanged : null, scope: scope),
          if (type == OrderType.project)
            // recorder-key-exempt: hands the callback on to its keyed field
            _ProjectPicker(header: header, onChanged: open ? onChanged : null, scope: scope),
        ],
      ),
    );
  }
}

/// The order a return order takes goods back from: a confirmed or invoiced
/// order of the same customer that is no return order itself, as the server
/// asks. What may be taken back from it the server answers when the draft is
/// saved.
class _ReturnedOrderPicker extends ConsumerWidget {
  const _ReturnedOrderPicker({required this.header, required this.onChanged, required this.scope});

  final CustomerOrderHeader header;

  /// Null while nothing may change.
  final ValueChanged<CustomerOrderHeader>? onChanged;
  final OrderHeaderScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final orders = ref.watch(businessOrdersProvider(scope.workspaceId)).value?.orders ??
        const <CustomerOrder>[]; // empty-ok: no orders read yet means nothing to choose, and the field says so
    final candidates = [
      for (final o in orders)
        if (o.subjectId == scope.subjectId &&
            o.id != scope.orderId &&
            o.type != OrderType.returnOrder &&
            (o.status == OrderStatus.confirmed || o.status == OrderStatus.invoiced))
          (o.id, o.reference ?? l10n.orderDocName),
    ];
    final current = header.returnsOrderId;
    // the order already named stays a choice, so the field shows it while the list is read or after it changed
    final items = [
      if (current != null && !candidates.any((c) => c.$1 == current)) (current, current),
      ...candidates,
    ];
    final change = onChanged;
    return AppDropdownField<String>(
      key: const ValueKey('order-returns-order'),
      label: l10n.orderReturnsField,
      value: current,
      items: items,
      itemKey: (id) => ValueKey('order-returns-$id'),
      helper: items.isEmpty ? l10n.orderReturnsNone : null,
      onChanged: change == null
          ? null
          : (id) => change(header.withKind(OrderType.returnOrder, returnsOrderId: id)),
    );
  }
}

/// The project a project order is for: a project of the business's project book, read through the money seam
/// the app wires to it.
class _ProjectPicker extends ConsumerWidget {
  const _ProjectPicker({required this.header, required this.onChanged, required this.scope});

  final CustomerOrderHeader header;

  /// Null while nothing may change.
  final ValueChanged<CustomerOrderHeader>? onChanged;
  final OrderHeaderScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final projects = ref.watch(orderProjectChoicesProvider(scope.workspaceId)).value ??
        const []; // empty-ok: no project book read yet means nothing to choose, and the field says so
    final current = header.projectId;
    final items = [
      if (current != null && !projects.any((p) => p.id == current)) (current, current),
      for (final p in projects) (p.id, p.title),
    ];
    final change = onChanged;
    return AppDropdownField<String>(
      key: const ValueKey('order-project'),
      label: l10n.projectsKindProject,
      value: current,
      items: items,
      itemKey: (id) => ValueKey('order-project-$id'),
      helper: items.isEmpty ? l10n.orderProjectNone : null,
      onChanged: change == null ? null : (id) => change(header.withKind(OrderType.project, projectId: id)),
    );
  }
}
