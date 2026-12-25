// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/files/file_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../l10n/app_localizations.dart';
import '../../stock/providers/workspace_units_providers.dart';
import '../domain/take_on_kind.dart';
import '../domain/take_on_workbook.dart';
import 'take_on_texts.dart';

/// One [kind] a person may bring into a business: its name, what a file of it holds, and what can be done.
class TakeOnKindCard extends ConsumerWidget {
  /// The card of [kind] for the business [workspaceId].
  const TakeOnKindCard({required this.kind, required this.workspaceId, super.key});

  /// What a file brings.
  final TakeOnKind kind;

  /// The id of the business, whose units the template names.
  final String workspaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return KitCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(header: true, child: Text(takeOnKindText(l10n, kind), style: theme.textTheme.titleMedium)),
          const SizedBox(height: AppSpacing.xs),
          Text(_holds(l10n), style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: [
              KitActionButton(
                key: ValueKey('take-on-template-${kind.wire}'),
                label: l10n.takeOnTemplateGet,
                tonal: true,
                onPressed: () => _saveTemplate(context, ref),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// What a file of this kind holds, in one sentence.
  String _holds(AppLocalizations l10n) => switch (kind) {
    TakeOnKind.customers => l10n.takeOnHoldsCustomers,
    TakeOnKind.suppliers => l10n.takeOnHoldsSuppliers,
    TakeOnKind.items => l10n.takeOnHoldsItems,
    TakeOnKind.stock => l10n.takeOnHoldsStock,
  };

  /// Saves the empty table for this kind, in the person's language and format and with the units of the business.
  Future<void> _saveTemplate(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final locale = appFormatOf(context).locale;
    await runGuarded(
      context,
      domain: 'take_on',
      message: 'the template was not saved',
      errorText: l10n.takeOnTemplateFailed,
      action: () async {
        final columns = await takeOnWords(l10n, locale: locale, units: await pickableUnitsOf(ref, workspaceId));
        final bytes = Uint8List.fromList(takeOnTemplate(kind, takeOnFileWords(l10n, kind, columns)));
        final name = '${safeFileSlug(l10n.takeOnTemplateFile(takeOnKindText(l10n, kind)))}.xlsx';
        Future<void> deliver() async {
          if (!context.mounted) return;
          final delivery = await deliverFile(context, ref, bytes: bytes, fileName: name);
          if (!context.mounted) return;
          announceFileDelivery(context, delivery, retry: deliver);
        }

        await deliver();
      },
    );
  }
}
