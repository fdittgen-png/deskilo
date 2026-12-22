// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the seller's editor of a billing customer: the name or company
// they are billed under, the postal identity, the tax numbers and a contact for
// the invoice. Domain-first: the pure rules run before anything is sent; the
// server's own refusals (a stale revision, no right) come back as a closed
// outcome of the command and are worded here, the sheet staying open.
import 'package:flutter/material.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/parties/customer_capacity.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/billing_customer_commands.dart';
import '../../domain/billing_customer.dart';
import '../../domain/customer_group.dart';
import '../../domain/sales_policy.dart';
import '../customer_group_words.dart';
import '../orders/partial_delivery_field.dart';
import '../payment_method_labels.dart';
import 'billing_party_fields.dart';

/// Opens the editor. [existing] edits a customer (at the revision it was read);
/// null creates one. [may] says what else the sheet offers: `capacity` the
/// business/person choice, which needs the right to issue invoices,
/// `paymentMethod` how the customer usually pays, which only an order reads
/// (sales orders on), `partialDelivery` whether orders may be delivered to it in parts (goods deliveries on too), and
/// `groups` the customer groups of the business. Returns true when something was saved.
Future<bool> showBillingCustomerSheet(
  BuildContext context, {
  required BillingCustomerCommands commands,
  required String workspaceId,
  BillingParty? existing,
  required ({bool capacity, bool paymentMethod, bool partialDelivery, List<CustomerGroup> groups}) may,
  VoidCallback? onStale,
}) {
  final l10n = context.l10n;
  final form = _BillingCustomerForm(
    existing,
    canSetCapacity: may.capacity,
    canSetPaymentMethod: may.paymentMethod,
    offersPartialDelivery: may.partialDelivery,
    workspaceId: workspaceId,
    groups: may.groups,
    onStale: onStale,
  );
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: existing == null
          ? l10n.billingCustomerNewTitle
          : l10n.billingCustomerEditTitle,
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('billing-customer-save'),
      onDispose: form.party.dispose,
      // the party's own problems, worded as the one identity form words them
      validate: () => form.party.problems(l10n),
      onSubmit: () => form.submit(l10n, commands, workspaceId),
      builder: (context, refresh) => form.widgets(context, l10n, refresh),
    ),
  );
}

/// The state of one open editor: its fields, the capacity and the usual payment method being chosen.
class _BillingCustomerForm {
  _BillingCustomerForm(this.existing, {required this.canSetCapacity, required this.canSetPaymentMethod, required this.offersPartialDelivery, required this.workspaceId, required this.groups, this.onStale})
    : party = BillingPartyFields(existing?.draft),
      capacity = existing?.capacity,
      paymentMethod = existing?.paymentMethod,
      groupId = existing?.group?.id;

  final BillingParty? existing;
  final bool canSetCapacity;

  /// The identity's fields: the one form every billing party is entered in.
  final BillingPartyFields party;
  String? capacity;
  bool _capacityChanged = false;

  /// Whether the editor offers how the customer usually pays.
  final bool canSetPaymentMethod;

  /// How the customer usually pays, as chosen; null: none.
  PaymentMethod? paymentMethod;
  bool _paymentMethodChanged = false;

  /// Every customer group of the business, archived ones included.
  final List<CustomerGroup> groups;

  /// The group the customer is in, as chosen; null: none.
  String? groupId;
  bool _groupChanged = false;

  /// The groups the customer may be put in: those in use, and the one it is in even when it was archived since.
  List<CustomerGroup> get _choices => [
    for (final g in groups)
      if (!g.archived || g.id == existing?.group?.id) g,
  ];

  /// The business the customer is of.
  final String workspaceId;

  /// Whether the editor offers the partial delivery of the customer's orders, and what was chosen there.
  final bool offersPartialDelivery;
  final partialDelivery = PartialDeliveryChoice();

  /// A member that chose a billing identity is no customer of a group, and a business without groups has no choice.
  bool get _canSetGroup => (existing?.isCustomerOnly ?? true) && _choices.isNotEmpty;
  final _attempt = BillingCustomerCreateAttempt();

  BillingPartyDraft read() => party.read();

  /// #4639 -- told when the server says the record changed or is gone: whoever
  /// opened the sheet reads the customers again, so opening it again shows
  /// the current record, not the one that was refused.
  final VoidCallback? onStale;

  /// Sends the draft; null when saved, else the sentence to show.
  Future<String?> submit(
    AppLocalizations l10n,
    BillingCustomerCommands commands,
    String workspaceId,
  ) async {
    final stated = canSetCapacity && _capacityChanged ? capacity : null;
    final saved = existing;
    final outcome = saved == null
        ? await commands.create(workspaceId, read(), capacity: stated, attempt: _attempt)
        : await commands.save(workspaceId, saved, read(), capacity: stated);
    if (outcome case CommandRefused(
      refusal: Refusal(
        cause: BillingCustomerRefusal(kind: BillingCustomerRefusalKind.stale || BillingCustomerRefusalKind.unknownCustomer),
      ),
    )) {
      onStale?.call();
    }
    // the usual method is its own command: sent once the identity is saved, for the customer it was saved as
    if (outcome case CommandDone(value: final subjectId) when canSetPaymentMethod && _paymentMethodChanged) {
      final method = await commands.setPaymentMethod(workspaceId, subjectId, paymentMethod);
      if (method is! CommandDone) return l10n.billingCustomerPaymentMethodNotSaved;
      _paymentMethodChanged = false;
    }
    // so is the group
    if (outcome case CommandDone(value: final subjectId) when _groupChanged) {
      final problem = await commands.groups.give(workspaceId, subjectId, groupId);
      if (problem != null) return l10n.billingCustomerGroupNotSaved(customerGroupProblemText(l10n, problem));
      _groupChanged = false;
    }
    // and so is whether it may be delivered in parts
    if (outcome case CommandDone(value: final subjectId) when partialDelivery.touched) {
      final kept = await commands.policies
          .setPartialDelivery(workspaceId, SalesPolicyScope.customer, subjectId, allowed: partialDelivery.own);
      if (!kept) return l10n.billingCustomerPartialDeliveryNotSaved;
      partialDelivery.saved();
    }
    return switch (outcome) {
      CommandDone() => null,
      CommandRefused(refusal: Refusal(cause: BillingDraftInvalid())) =>
        l10n.billingCustomerNameNeeded,
      CommandRefused(refusal: Refusal(cause: final BillingCustomerRefusal r)) =>
        _refusalText(l10n, r.kind),
      _ => l10n.billingCustomerSaveFailed,
    };
  }

  List<Widget> widgets(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh,
  ) => [
    ...party.widgets(l10n, refresh),
    if (canSetCapacity) ..._capacityChoice(context, l10n, refresh),
    if (canSetPaymentMethod) ..._paymentMethodChoice(context, l10n, refresh),
    if (_canSetGroup) ..._groupChoice(l10n, refresh),
    // a member that chose a billing identity has no word of its own: its orders follow the business
    if (offersPartialDelivery && (existing?.isCustomerOnly ?? true))
      PartyPartialDeliveryField(
        workspaceId: workspaceId,
        party: (scope: SalesPolicyScope.customer, id: existing?.subjectId),
        above: SalesPolicyScope.aboveCustomer(groupId),
        choice: partialDelivery,
        onChanged: refresh,
      ),
  ];

  /// The group the customer is sorted into: one of the business's, or none. An archived one is marked.
  List<Widget> _groupChoice(AppLocalizations l10n, VoidCallback refresh) => [
    const FormGap(),
    AppDropdownField<String>(
      key: const ValueKey('billing-customer-group'),
      label: l10n.billingCustomerGroup,
      value: groupId ?? '',
      items: [
        ('', l10n.billingCustomerGroupNone),
        for (final g in _choices)
          (g.id, g.archived ? '${g.name} (${l10n.billingCustomerArchivedMark})' : g.name),
      ],
      itemKey: (id) => ValueKey('billing-customer-group-${id.isEmpty ? 'none' : id}'),
      onChanged: (chosen) {
        groupId = (chosen == null || chosen.isEmpty) ? null : chosen;
        _groupChanged = true;
        refresh();
      },
    ),
  ];

  /// How the customer usually pays: a method of the app's list, or none. A new order of the customer takes it.
  List<Widget> _paymentMethodChoice(BuildContext context, AppLocalizations l10n, VoidCallback refresh) => [
    const FormGap(),
    AppDropdownField<String>(
      key: const ValueKey('billing-customer-payment-method'),
      label: l10n.billingCustomerPaymentMethod,
      value: paymentMethod?.wireName ?? '',
      items: [
        ('', l10n.orderPaymentMethodNone),
        for (final method in PaymentMethod.displayOrder) (method.wireName, paymentMethodLabel(l10n, method)),
      ],
      itemKey: (wire) => ValueKey('billing-customer-payment-method-${wire.isEmpty ? 'none' : wire}'),
      helper: l10n.billingCustomerPaymentMethodHelper,
      onChanged: (chosen) {
        paymentMethod = PaymentMethod.fromWire(chosen);
        _paymentMethodChanged = true;
        refresh();
      },
    ),
  ];

  /// The business/person choice, a menu (a choice nobody has to re-state when
  /// they only edit an address).
  List<Widget> _capacityChoice(
    BuildContext context,
    AppLocalizations l10n,
    VoidCallback refresh,
  ) {
    String name(String? value) => switch (CustomerCapacity.fromWire(value)) {
      CustomerCapacity.business => l10n.billingCustomerBusiness,
      CustomerCapacity.consumer => l10n.billingCustomerConsumer,
      null => l10n.billingCustomerUnstated,
    };
    return [
      const FormGap(),
      // #4643 -- the kit's choice control, never a menu over a decorator
      AppDropdownField<String>(
        key: const ValueKey('billing-customer-capacity'),
        label: l10n.billingCustomerCapacity,
        value: capacity ?? '',
        items: [for (final v in const ['business', 'consumer', '']) (v, name(v.isEmpty ? null : v))],
        onChanged: (chosen) {
          capacity = (chosen == null || chosen.isEmpty) ? null : chosen;
          _capacityChanged = true;
          refresh();
        },
      ),
      const FormGap.small(),
      Text(
        l10n.billingCustomerCapacityHelper,
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ];
  }
}


String _refusalText(AppLocalizations l10n, BillingCustomerRefusalKind kind) =>
    switch (kind) {
      BillingCustomerRefusalKind.stale => l10n.billingCustomerStale,
      BillingCustomerRefusalKind.notAllowed => l10n.billingCustomerNotAllowed,
      BillingCustomerRefusalKind.unknownCustomer => l10n.billingCustomerGone,
      BillingCustomerRefusalKind.nameNeeded => l10n.billingCustomerNameNeeded,
      BillingCustomerRefusalKind.other => l10n.billingCustomerSaveFailed,
    };
