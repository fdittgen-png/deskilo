// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an old address of a record says once that record was joined into another: that it was, and the way to the one that
// stays. An address is found in a search, a notification or a document of before.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/empty_state.dart';
import '../../providers/workspace_providers.dart';

/// The record [id] was joined into; null when it stands for itself, or when this reader does not read it.
String? watchJoinedInto(WidgetRef ref, String id) {
  final kept = ref.watch(joinedRecordsProvider).settled?.keptOf(id) ?? id;
  return kept == id ? null : kept;
}

/// Says that the record of this address was joined with the record [into], and opens that one on a tap.
class JoinedRecordView extends ConsumerWidget {
  const JoinedRecordView({super.key, required this.into, required this.onOpen});

  final String into;

  /// Opens the record that stays.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final name = (ref.watch(memberNamesProvider).settled?[into] ?? '').trim();
    return Center(
      child: SingleChildScrollView(
        child: Column(
          key: const ValueKey('record-went-into'),
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(
              icon: Icons.merge,
              title: name.isEmpty ? l10n.recordWentIntoOther : l10n.recordWentInto(name),
              subtitle: l10n.recordWentIntoHint,
            ),
            FilledButton(
              key: const ValueKey('record-went-into-open'),
              onPressed: onOpen,
              child: Text(l10n.recordWentIntoOpen),
            ),
            const SizedBox(height: AppSpacing.lg),
          ],
        ),
      ),
    );
  }
}
