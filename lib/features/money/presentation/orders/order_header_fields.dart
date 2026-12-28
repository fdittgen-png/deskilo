// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an order says beside what decides it (its kind, order_kind_fields.dart, stands in the first card): the fields of the
// revision's header store, one list drawn by the order editor under the lines, so a later header field is one entry here
// and one key on the server, not a new layout. The first is the order's currency: shown, not chosen, since an order is in
// the business's currency and keeps the one it was confirmed in. The second is
// how the order will be paid: a method of the app's list, or none; a new order
// the issuer leaves it on takes the customer's usual method on the server. The
// third is the discount on the whole order (order_discount_field.dart). The
// last is the person to talk to at the customer (order_contact_field.dart).
// Before it, how the goods change hands and where they go (document_handover_field.dart).
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/customer_order.dart';
import '../../domain/payment_method.dart';
import '../../providers/billing_customer_providers.dart';
import '../payment_method_labels.dart';
import '../screens/money_view_data.dart';
import '../standalone/document_section_head.dart';
import '../widgets/document_handover_field.dart';
import 'order_contact_field.dart';
import 'order_discount_field.dart';
import 'partial_delivery_field.dart';

/// What a header field may need beside the header: the business, the customer
/// chosen (null before one is), the order being edited (null for a new one),
/// whether the order's kind is fixed (it is from the first confirmation on) and
/// the part of the delivery term that stopped the last save (null for none).
typedef OrderHeaderScope = ({
  String workspaceId,
  String? subjectId,
  String? orderId,
  bool typeFixed,
  String? termRefused,
});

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
  _OrderCurrencyField(),
  _OrderPaymentMethodField(),
  _OrderDiscountField(),
  _OrderHandoverField(),
  _OrderPoliciesField(),
  _OrderContactField(),
];

/// The header store's fields of the draft being edited, one under the other, under a heading of their own.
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
      const SizedBox(height: AppSpacing.lg),
      DocumentSectionHead(icon: Icons.tune, title: context.l10n.orderMoreAbout),
      for (final field in _fields)
        // recorder-key-exempt: each field draws its own control, keyed by the field
        field.build(context, header: header, onChanged: onChanged, locked: locked, scope: scope),
    ],
  );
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

/// What the order says of each policy whose function is on: whether it may be delivered in parts, whether it gets delivery
/// charges. A return order has neither. A draft may change it whenever it is edited; a confirmed revision keeps what it was
/// confirmed with.
class _OrderPoliciesField implements _OrderHeaderField {
  const _OrderPoliciesField();

  @override
  Widget build(
    BuildContext context, {
    required CustomerOrderHeader header,
    required ValueChanged<CustomerOrderHeader> onChanged,
    required bool locked,
    required OrderHeaderScope scope,
  }) => Consumer(
    builder: (context, ref, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header.type != OrderType.returnOrder)
          for (final policy in MoneyViewData.gates(ref).salesPolicies)
            OrderPolicyField(
              key: ValueKey('order-${policy.slug}-field'),
              policy: policy,
              workspaceId: scope.workspaceId,
              subjectId: scope.subjectId,
              own: header.policies.said(policy),
              onChanged: locked
                  ? null
                  : (allowed) => onChanged(header.withPolicies(header.policies.withPolicy(policy, allowed: allowed))),
            ),
      ],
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
          termRefused: scope.termRefused,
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
