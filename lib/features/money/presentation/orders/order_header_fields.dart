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
// The second is the order's currency: shown, not chosen, since an order is in
// the business's currency and keeps the one it was confirmed in. The third is
// how the order will be paid: a method of the app's list, or none; a new order
// the issuer leaves it on takes the customer's usual method on the server. The
// fourth is the discount on the whole order (order_discount_field.dart). The
// fifth is the person to talk to at the customer (order_contact_field.dart).
// Then how the goods change hands and where they go (document_handover_field.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/customer_order.dart';
import '../../domain/payment_method.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_order_providers.dart';
import '../payment_method_labels.dart';
import '../screens/money_view_data.dart';
import '../widgets/document_handover_field.dart';
import 'order_contact_field.dart';
import 'order_discount_field.dart';
import 'order_text.dart';
import 'partial_delivery_field.dart';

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
const List<_OrderHeaderField> _fields = [
  _OrderTypeField(),
  _OrderCurrencyField(),
  _OrderPaymentMethodField(),
  _OrderDiscountField(),
  _OrderHandoverField(),
  _OrderPartialDeliveryField(),
  _OrderContactField(),
];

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

/// The currency every price of the order is in: the one the header states
/// (the server writes it on every save), else the business's, which the server
/// states for a new order. It is shown and never chosen: no order is in
/// another currency than the business's, and the server keeps the one an order
/// was confirmed in.
class _OrderCurrencyField implements _OrderHeaderField {
  const _OrderCurrencyField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) {
    final currency = header.currency ?? appFormatOf(context).currencyCode;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      // a picker holding the one currency the order may be in, never open: the same field the kind uses when fixed
      child: AppDropdownField<String>(
        key: const ValueKey('order-currency'),
        label: context.l10n.orderCurrencyField,
        value: currency,
        items: [(currency, currency)],
        itemKey: (code) => ValueKey('order-currency-$code'),
        helper: context.l10n.orderCurrencyHelper,
        onChanged: null,
      ),
    );
  }
}

/// How the order will be paid: a method of the app's list, or none. A draft
/// may change it whenever it is edited; a confirmed revision keeps the one it
/// was confirmed with.
class _OrderPaymentMethodField implements _OrderHeaderField {
  const _OrderPaymentMethodField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) =>
      // recorder-key-exempt: hands the callback on; the picker inside carries its key
      _OrderPaymentMethodInput(header: header, onChanged: onChanged, locked: locked, scope: scope);
}

/// The method picker. A new order whose method the issuer has not touched
/// shows the customer's usual method, which the server gives it when the draft
/// is first saved; choosing "None" there keeps it out.
class _OrderPaymentMethodInput extends ConsumerWidget {
  const _OrderPaymentMethodInput({
    required this.header,
    required this.onChanged,
    required this.locked,
    required this.scope,
  });

  final CustomerOrderHeader header;
  final ValueChanged<CustomerOrderHeader> onChanged;
  final bool locked;
  final OrderHeaderScope scope;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // only a new order takes the customer's method, and only while its first save names none
    final fromCustomer = scope.orderId == null && !header.statesPaymentMethod;
    final usual = fromCustomer
        ? ref
              .watch(billingCustomersProvider(scope.workspaceId))
              .value
              ?.where((c) => c.subjectId == scope.subjectId)
              .firstOrNull // empty-ok: a customer not read yet has no usual method to show; the server still gives it
              ?.paymentMethod
        : null;
    final shown = fromCustomer ? usual : header.paymentMethod;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AppDropdownField<String>(
        key: const ValueKey('order-payment-method'),
        label: l10n.orderPaymentMethodField,
        value: shown?.wireName ?? '',
        items: [
          ('', l10n.orderPaymentMethodNone),
          for (final method in PaymentMethod.displayOrder) (method.wireName, paymentMethodLabel(l10n, method)),
        ],
        itemKey: (wire) => ValueKey('order-payment-method-${wire.isEmpty ? 'none' : wire}'),
        helper: fromCustomer && usual != null ? l10n.orderPaymentMethodFromCustomer : null,
        onChanged: locked ? null : (wire) => onChanged(header.withPaymentMethod(PaymentMethod.fromWire(wire))),
      ),
    );
  }
}

/// The discount on the whole order, in percent, which stands in place of what was agreed with the customer. A draft may
/// change it whenever it is edited; a confirmed revision keeps the one it was confirmed with.
class _OrderDiscountField implements _OrderHeaderField {
  const _OrderDiscountField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) =>
      // recorder-key-exempt: hands the callback on; the field inside carries its key
      OrderDiscountInput(header: header, onChanged: onChanged, locked: locked, confirmedBefore: scope.typeFixed);
}

/// Whether the order may be delivered in parts, where goods leave on deliveries; a return order delivers none. A draft may
/// change it whenever it is edited; a confirmed revision keeps what it was confirmed with.
class _OrderPartialDeliveryField implements _OrderHeaderField {
  const _OrderPartialDeliveryField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) => Consumer(
    builder: (context, ref, _) => header.type == OrderType.returnOrder || !MoneyViewData.gates(ref).goodsDeliveryOn
        ? const SizedBox.shrink()
        : OrderPartialDeliveryField(
            key: const ValueKey('order-partial-delivery-field'),
            workspaceId: scope.workspaceId,
            subjectId: scope.subjectId,
            own: header.policies.partialDelivery,
            onChanged: locked
                ? null
                : (allowed) => onChanged(header.withPolicies(header.policies.withPartialDelivery(allowed: allowed))),
          ),
  );
}

/// How the order's goods change hands and where they go; nothing on a return order, which moves no goods.
class _OrderHandoverField implements _OrderHeaderField {
  const _OrderHandoverField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) => header.type == OrderType.returnOrder
      ? const SizedBox.shrink()
      : DocumentHandoverField(
          key: const ValueKey('order-handover-field'),
          workspaceId: scope.workspaceId,
          subjectId: scope.subjectId,
          handover: header.handover,
          isNew: scope.orderId == null,
          retail: header.type == OrderType.retail,
          onChanged: locked ? null : (handover) => onChanged(header.withHandover(handover)),
        );
}

/// The person the order names to talk to at its customer: one of the persons suggested for that customer, a person
/// typed, or nobody. A draft may change it whenever it is edited; a confirmed revision keeps the copy it was
/// confirmed with.
class _OrderContactField implements _OrderHeaderField {
  const _OrderContactField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) => OrderContactInput(
    // a new customer is a new list of persons: the field starts again from what the header names
    key: ValueKey('order-contact-of-${scope.subjectId}'),
    workspaceId: scope.workspaceId,
    subjectId: scope.subjectId,
    header: header,
    onChanged: onChanged,
    locked: locked,
  );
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
