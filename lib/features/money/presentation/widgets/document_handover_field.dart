// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a quote or an order being edited change hands and, when they are delivered, which of the customer's
// addresses they go to. An address is chosen, never typed here: the customer's record keeps the addresses, and the server
// copies the one chosen into the document.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../domain/customer_address.dart';
import '../../domain/document_handover.dart';
import '../../domain/sales_policy_setting.dart';
import '../../providers/billing_customer_providers.dart';
import '../../providers/customer_address_providers.dart';
import '../screens/money_view_data.dart';
import 'document_handover_lines.dart';

/// The choice of the customer's own address, beside the ids of the saved ones.
const _own = 'customer';

/// The two choices of a document's handover; nothing while the business delivers no goods.
class DocumentHandoverField extends ConsumerWidget {
  const DocumentHandoverField({
    super.key,
    required this.workspaceId,
    required this.subjectId,
    required this.handover,
    required this.isNew,
    required this.onChanged,
    this.retail = false,
  });

  final String workspaceId;

  /// The document's customer; null before one is chosen.
  final String? subjectId;
  final DocumentHandover handover;

  /// Whether the document was never saved: what it does not say, its first save decides.
  final bool isNew;

  /// A retail order, whose goods are handed over at the counter when it says nothing.
  final bool retail;

  /// Takes the document's handover as changed; null locks the choices.
  final ValueChanged<DocumentHandover>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!MoneyViewData.gates(ref).goodsDeliveryOn) return const SizedBox.shrink();
    final l10n = context.l10n;
    final change = onChanged;
    final mode = handover.mode;
    final first = retail ? DeliveryMode.counter : defaultDeliveryModeOf(ref.watch(activeSettingsProvider));
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppDropdownField<DeliveryMode>(
            key: const ValueKey('document-delivery-mode'),
            label: l10n.handoverField,
            value: mode,
            items: [
              for (final m in DeliveryMode.values)
                // a word this app does not know stays a choice while the document holds it, so it is not lost
                if (m != DeliveryMode.unknown || mode == m) (m, deliveryModeLabel(l10n, m, word: handover.modeWord)),
            ],
            itemKey: (m) => ValueKey('document-delivery-mode-${m.name}'),
            helper: isNew && mode == null ? l10n.handoverModeUnsaid(deliveryModeLabel(l10n, first)) : null,
            onChanged: change == null
                ? null
                : (m) {
                    if (m != null && m != mode) change(handover.withMode(m));
                  },
          ),
          if ((mode, subjectId) case (DeliveryMode.delivered, final subject?))
            // recorder-key-exempt: hands the callback on; the menu inside carries its key
            _AddressChoice(workspaceId: workspaceId, subjectId: subject, handover: handover, onChanged: change),
        ],
      ),
    );
  }
}

/// Which of the customer's addresses the goods go to: its own or a saved one that is not archived.
class _AddressChoice extends ConsumerWidget {
  const _AddressChoice({
    required this.workspaceId,
    required this.subjectId,
    required this.handover,
    required this.onChanged,
  });

  final String workspaceId;
  final String subjectId;
  final DocumentHandover handover;

  /// Takes the handover with the address chosen; null locks the choice.
  final ValueChanged<DocumentHandover>? onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final customers = billingCustomersWithOneTimeProvider(workspaceId);
    final saved = customerAddressesProvider((workspaceId: workspaceId, subjectId: subjectId));
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: AsyncReadBody.part(
        value: ref.watch(customers),
        onRetry: () => ref.invalidate(customers),
        retryKey: const ValueKey('document-delivery-customer-retry'),
        // a member of the business is no billing customer: only its own address is there to choose
        data: (all) => all.any((c) => c.subjectId == subjectId)
            ? AsyncReadBody.part(
                value: ref.watch(saved),
                onRetry: () => ref.invalidate(saved),
                retryKey: const ValueKey('document-delivery-address-retry'),
                data: (addresses) => _menu(context, addresses),
              )
            : _menu(context, const []),
      ),
    );
  }

  /// The menu over [addresses], the one the document holds kept among them when it is archived by now.
  Widget _menu(BuildContext context, List<CustomerAddress> addresses) {
    final l10n = context.l10n;
    final change = onChanged;
    final held = handover.delivery;
    final heldId = held?.addressId;
    final open = [for (final a in addresses) if (!a.archived) a];
    return AppDropdownField<String>(
      key: const ValueKey('document-delivery-address'),
      label: l10n.handoverAddressField,
      value: held == null ? null : heldId ?? _own,
      items: [
        (_own, l10n.handoverAddressCustomer),
        for (final a in open) (a.id, a.draft.label),
        if (heldId != null && !open.any((a) => a.id == heldId)) (heldId, held?.draft.label ?? heldId),
      ],
      itemKey: (id) => ValueKey('document-delivery-address-$id'),
      helper: held == null
          ? l10n.handoverAddressUnsaid
          : held.taken
          ? handoverAddressText(l10n, held.draft)
          : null,
      onChanged: change == null
          ? null
          : (id) {
              if (id != null) change(handover.withAddress(id == _own ? null : id));
            },
    );
  }
}
