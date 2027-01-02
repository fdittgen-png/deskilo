// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What decides an order, for the first card of the editor: its kind (a sales, return, project or retail order), and what the
// kind names, the order a return order takes goods back from or the project the order is for. The server keeps the kind on
// the order and decides its rules; the fields offer what the server would accept and say nothing of what a return may take
// back, which the server answers when the draft is saved.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/customer_order.dart';
import '../../domain/order_project_choice.dart';
import '../../providers/sales_list_providers.dart';
import 'order_header_fields.dart' show OrderHeaderScope;
import 'order_text.dart';

/// The projects an order may be for, as the editor read them: null while the project book is not available, the reading
/// again after a failure, the project proposed (null: none is) and the title of the one the saved draft names.
typedef OrderProjects = ({
  AsyncValue<List<OrderProjectChoice>>? read,
  VoidCallback readAgain,
  String? proposedId,
  String? savedTitle,
});

/// The fields of the kind of the order [header] speaks of: the kind itself, and beside it what the kind names, null where
/// there is nothing to name. [onChanged] takes the header with the person's choice; null while nothing may change. Once the
/// order was confirmed nothing here changes.
({Widget type, Widget? names}) orderKindFields({
  required CustomerOrderHeader header,
  required ValueChanged<CustomerOrderHeader>? onChanged,
  required OrderHeaderScope scope,
  required OrderProjects projects,
}) {
  final change = scope.typeFixed ? null : onChanged;
  final read = projects.read;
  // a sales order says that it is for no project where there is one it could be for, or the projects are not known
  // #4414 kept: only whether the field stands; it shows the failure itself
  final unread = read?.hasError ?? false;
  final asksProject = !scope.typeFixed && (unread || (read?.value?.any((p) => !p.closed) ?? false));
  return (
    // recorder-key-exempt: hands the callback on to its keyed field
    type: _OrderTypePicker(header: header, onChanged: change, fixed: scope.typeFixed, offersProject: read != null),
    names: switch (header.type) {
      // recorder-key-exempt: hands the callback on to its keyed field
      OrderType.returnOrder => _ReturnedOrderPicker(header: header, onChanged: change, scope: scope),
      OrderType.project || OrderType.sales when header.type == OrderType.project || asksProject =>
        // recorder-key-exempt: hands the callback on to its keyed field
        _ProjectPicker(header: header, onChanged: change, projects: projects),
      _ => null,
    },
  );
}

/// The kind picker. The project order is offered only while the project book is available, as its pages are; an order that
/// is one already keeps it shown.
class _OrderTypePicker extends StatelessWidget {
  const _OrderTypePicker({required this.header, required this.onChanged, required this.fixed, required this.offersProject});

  final CustomerOrderHeader header;

  /// Null while nothing may change.
  final ValueChanged<CustomerOrderHeader>? onChanged;

  /// Whether the kind stands since the order was confirmed.
  final bool fixed;
  final bool offersProject;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final type = header.type;
    final change = onChanged;
    return AppDropdownField<OrderType>(
      key: const ValueKey('order-type'),
      label: l10n.orderTypeField,
      value: type,
      items: [
        for (final t in OrderType.values)
          if (t != OrderType.project || offersProject || type == OrderType.project) (t, orderTypeLabel(l10n, t)),
      ],
      itemKey: (t) => ValueKey('order-type-${t.wire}'),
      helper: fixed ? l10n.orderTypeFixedHelper : null,
      // the kind is sent whole: what the new kind does not name is dropped with the old one
      onChanged: change == null
          ? null
          : (t) {
              if (t != null && t != type) change(header.withKind(t));
            },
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
    final orders = switch (scope.subjectId) {
      final subject? => ref.watch(ordersOfCustomerProvider((workspaceId: scope.workspaceId, subjectId: subject))).value,
      null => null,
    } ?? const <CustomerOrderRow>[]; // empty-ok: no orders read yet means nothing to choose, and the field says so
    final candidates = [
      for (final o in orders)
        if (o.id != scope.orderId &&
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

/// The project the order is for, or none: a project of the business's project book. Naming one makes the order a project
/// order, and "Not for a project" a sales order. A closed project is offered to no order; one that names it keeps it. A book that could not be read is said, with the way to read it again.
class _ProjectPicker extends StatelessWidget {
  const _ProjectPicker({required this.header, required this.onChanged, required this.projects});

  final CustomerOrderHeader header;

  /// Null while nothing may change.
  final ValueChanged<CustomerOrderHeader>? onChanged;
  final OrderProjects projects;

  /// The choice that names no project.
  static const _none = '';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final read = projects.read;
    final failure = read?.error;
    final known = read?.value ?? const <OrderProjectChoice>[]; // empty-ok: nothing read is nothing to choose, and the field says which it is
    final current = header.projectId;
    final change = onChanged;
    final field = AppDropdownField<String>(
      key: const ValueKey('order-project'),
      label: l10n.projectsKindProject,
      // a project order that names none yet shows an empty field, which the server asks for
      value: header.type == OrderType.project ? current : _none,
      items: [
        (_none, l10n.orderProjectNotFor),
        // the project already named stays a choice, so the field shows it while the book is read or after it changed
        if (current != null && !known.any((p) => p.id == current)) (current, projects.savedTitle ?? current),
        for (final p in known)
          if (!p.closed || p.id == current) (p.id, p.title),
      ],
      itemKey: (id) => ValueKey('order-project-${id == _none ? 'none' : id}'),
      helper: switch (current) {
        _ when failure != null => l10n.orderProjectUnread,
        _ when known.any((p) => p.closed && p.id == current) => l10n.orderProjectClosed,
        final id? when id == projects.proposedId => l10n.orderProjectProposed,
        null when known.isEmpty => l10n.orderProjectNone,
        _ => null,
      },
      onChanged: change == null
          ? null
          : (id) => change(
              id == null || id == _none ? header.withKind(OrderType.sales) : header.withKind(OrderType.project, projectId: id),
            ),
    );
    if (failure == null) return field;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.sm, children: [
      field,
      ReadFailureBanner(error: failure, onRetry: projects.readAgain, retryKey: const ValueKey('order-projects-retry')),
    ]);
  }
}
