// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3556 (part 2) — one of my groups, over the documents it names on Me ›
// Finances: how many invoices it names and what they come to, one total
// per currency (never one figure across currencies), and each invoice
// that cannot be read now, left out of the totals. Rename, delete, and
// removing an unreadable invoice are here; filing an invoice is on its entry.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/me_kit/me_card.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/private_value.dart';
import '../../domain/invoice_groups.dart';
import '../../providers/invoice_group_providers.dart';
import 'invoice_group_rename.dart';

class InvoiceGroupHeader extends ConsumerWidget {
  const InvoiceGroupHeader({super.key, required this.view, required this.onDeleted, this.hides = false});

  final InvoiceGroupView view;

  /// Whether what they come to waits until it is asked for, as the amounts of the list do on a phone.
  final bool hides;
  final VoidCallback onDeleted;

  Future<void> _delete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('finances-group-delete-confirm'),
        content: Text(l10n.financesGroupDeleteConfirm(view.group.name)),
        actions: [
          TextButton(
            key: const ValueKey('finances-group-delete-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const ValueKey('finances-group-delete-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(MaterialLocalizations.of(context).deleteButtonTooltip),
          ),
        ],
      ),
    );
    if (yes != true || !context.mounted) return;
    final ok = await runGuarded(
      context,
      domain: 'money',
      message: 'invoice group delete failed',
      errorText: l10n.financesGroupFailed,
      action: () =>
          ref.read(invoiceGroupsProvider.notifier).delete(view.group.id),
    );
    if (ok) onDeleted();
  }

  Future<void> _remove(BuildContext context, WidgetRef ref, InvoiceRef item) =>
      runGuarded(
        context,
        domain: 'money',
        message: 'invoice group remove failed',
        errorText: context.l10n.financesGroupFailed,
        action: () => ref
            .read(invoiceGroupsProvider.notifier)
            .remove(view.group.id, item),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    final format = personalFormatOf(context);
    final quiet = text.bodySmall?.copyWith(color: t.secondaryText);
    final total = Text(
      [for (final (currency, cents) in view.totals) format.moneyNamed(currency).formatMinor(cents)].join(' · '),
      key: const ValueKey('finances-group-totals'),
      style: text.titleLarge?.copyWith(color: t.text).meDisplay,
    );
    return Padding(
      key: const ValueKey('finances-group-header'),
      padding: const EdgeInsets.only(left: MeSpace.s4, top: MeSpace.s2, right: MeSpace.s4),
      child: MeCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const MeFace.sign(Icons.folder_outlined),
                const SizedBox(width: MeSpace.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(view.group.name, style: text.titleMedium?.copyWith(color: t.text).meSelected),
                      Text(
                        l10n.invoicingInvoiceCount(view.count),
                        key: const ValueKey('finances-group-count'),
                        style: quiet,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  key: const ValueKey('finances-group-rename'),
                  tooltip: l10n.financesGroupRename,
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: () => showInvoiceGroupRename(context, view.group),
                ),
                IconButton(
                  key: const ValueKey('finances-group-delete'),
                  tooltip: l10n.financesGroupDelete,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => _delete(context, ref),
                ),
              ],
            ),
            if (view.totals.isNotEmpty) ...[
              const SizedBox(height: MeSpace.s2),
              if (hides)
                PrivateValue(
                  revealKey: const ValueKey('finances-group-totals-reveal'),
                  maskedText: [
                    for (final (currency, _) in view.totals) l10n.financesAmountMasked(currency),
                  ].join(' · '),
                  hiddenLabel: l10n.financesAmountHidden,
                  showLabel: l10n.financesShowAmount,
                  hideLabel: l10n.financesHideAmount,
                  inLine: true,
                  child: total,
                )
              else
                total,
            ],
            if (view.unreadable.isNotEmpty) ...[
              const SizedBox(height: MeSpace.s2),
              Text(
                l10n.financesGroupUnreadable(view.unreadable.length),
                key: const ValueKey('finances-group-unreadable'),
                style: quiet,
              ),
              for (final (i, item) in view.unreadable.indexed)
                Row(
                  key: ValueKey('finances-group-unreadable-$i'),
                  children: [
                    Expanded(child: Text(l10n.financesGroupUnreadableItem(item.number))),
                    IconButton(
                      key: ValueKey('finances-group-unreadable-remove-$i'),
                      tooltip: l10n.financesGroupRemove,
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _remove(context, ref, item.ref),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
