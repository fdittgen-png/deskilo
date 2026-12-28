// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the goods of a quote or an order being edited change hands and, when they are delivered, which of the customer's
// addresses they go to. An address is chosen, never typed here: the customer's record keeps the addresses, and the server
// copies the one chosen into the document. Where goods are collected or delivered, the delivery term is chosen here too.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/settings/active_settings.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart' show FormGap;
import '../../domain/document_handover.dart';
import '../../domain/sales_policy_setting.dart';
import '../screens/money_view_data.dart';
import 'customer_address_menu.dart';
import 'delivery_term_field.dart';
import 'document_handover_lines.dart';

/// The choices of a document's handover; nothing while the business delivers no goods.
class DocumentHandoverField extends ConsumerWidget {
  const DocumentHandoverField({
    super.key,
    required this.workspaceId,
    required this.subjectId,
    required this.handover,
    required this.isNew,
    required this.onChanged,
    this.retail = false,
    this.termRefused,
  });

  final String workspaceId;

  /// The document's customer; null before one is chosen.
  final String? subjectId;
  final DocumentHandover handover;

  /// Whether the document was never saved: what it does not say, its first save decides.
  final bool isNew;

  /// A retail order, whose goods are handed over at the counter when it says nothing.
  final bool retail;

  /// The part of the delivery term that stopped the last save; null for none.
  final String? termRefused;

  /// Takes the document's handover as changed; null locks the choices.
  final ValueChanged<DocumentHandover>? onChanged;

  /// Whether goods that change hands by [mode] leave the business: the customer collects them, or they are delivered.
  static bool _travels(DeliveryMode? mode) => mode == DeliveryMode.pickup || mode == DeliveryMode.delivered;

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
          if ((mode, subjectId) case (DeliveryMode.delivered, final subject?)) ...[
            const FormGap(),
            CustomerAddressMenu(
              keyPrefix: 'document-delivery',
              label: l10n.handoverAddressField,
              workspaceId: workspaceId,
              subjectId: subject,
              held: handover.delivery,
              unsaid: l10n.handoverAddressUnsaid,
              // recorder-key-exempt: hands the callback on; the menu inside carries its key
              onChanged: change == null ? null : (address) => change(handover.withAddress(address?.addressId)),
            ),
          ],
          // goods taken over at the counter or where they stand travel no way; a term kept from before can still be taken away
          if (handover.term != null || _travels(mode ?? (isNew ? first : null))) ...[
            const FormGap(),
            // recorder-key-exempt: hands the callback on; the fields inside carry their keys
            DeliveryTermField(handover: handover, refused: termRefused, onChanged: change),
          ],
        ],
      ),
    );
  }
}
