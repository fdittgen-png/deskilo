// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/counterpart.dart';
import '../../providers/counterpart_providers.dart';
import '../screens/money_view_data.dart';
import '../widgets/billing_party_link_texts.dart';

/// Says, where an order is cancelled or its rest closed, that the linked business reads the reason that is typed.
/// Nothing for an order that is not shared, or whose link has ended.
class CounterpartReasonShown extends ConsumerWidget {
  /// For the document [documentId] of [kind].
  const CounterpartReasonShown({required this.workspaceId, required this.kind, required this.documentId, super.key});

  final String workspaceId;
  final CounterpartKind kind;
  final String documentId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!MoneyViewData.gates(ref).linkedOrdersOn) return const SizedBox.shrink();
    final rows = ref.watch(counterpartsProvider(workspaceId)).settled ?? const <Counterpart>[]; // empty-ok: shared orders that cannot be read are none here, and the order is cancelled as ever
    final row = rows
        .where((r) => r.documents[kind] == documentId && r.state == CounterpartState.linked && r.sync?.theirs != null)
        .firstOrNull;
    if (row == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        context.l10n.counterpartReasonShown(filmedName(ref, row.partnerId ?? row.id, row.partner)),
        key: const ValueKey('counterpart-reason-shown'),
      ),
    );
  }
}
