// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/kit_action_button.dart';
import '../../../core/ui/kit/kit_card.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/take_on_kind.dart';
import 'take_on_bring.dart';
import 'take_on_template_button.dart';
import 'take_on_texts.dart';

/// One [kind] a person may bring into a business: its name, what a file of it holds, the choice of a file and
/// the template, and in the Demo an example. A file can also be dropped on the card.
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
    return TakeOnBringZone(
      kind: kind,
      workspaceId: workspaceId,
      onHandedOver: (id) async => unawaited(context.push(Routes.takeOnFile(id))),
      builder: (ways) => KitCard(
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
                  key: ValueKey('take-on-choose-${kind.wire}'),
                  label: l10n.takeOnChoose,
                  // the button waits for the person, in the picker and in the task
                  showProgress: false,
                  onPressed: ways.choose,
                ),
                if (ways.example case final example?)
                  KitActionButton(
                    key: ValueKey('take-on-example-${kind.wire}'),
                    label: l10n.takeOnExampleTake,
                    tonal: true,
                    // as above: the task that opens waits for the person
                    showProgress: false,
                    onPressed: example,
                  ),
                TakeOnTemplateButton(kind: kind, workspaceId: workspaceId),
              ],
            ),
          ],
        ),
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
}
