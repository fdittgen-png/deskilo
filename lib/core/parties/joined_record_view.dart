// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What an old address of a record says once that record was joined into another: that it was, and the way to the one that
// stays. An address is found in a search, a notification or a document of before.
import 'package:flutter/material.dart';

import '../l10n/context_l10n.dart';
import '../theme/app_spacing.dart';
import '../ui/empty_state.dart';

/// Says that the record of this address was joined with the one called [name] (null when that is not known), and opens that
/// one on a tap.
class JoinedRecordView extends StatelessWidget {
  const JoinedRecordView({super.key, required this.name, required this.onOpen});

  final String? name;

  /// Opens the record that stays.
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final called = (name ?? '').trim();
    return Center(
      child: SingleChildScrollView(
        child: Column(
          key: const ValueKey('record-went-into'),
          mainAxisSize: MainAxisSize.min,
          children: [
            EmptyState(
              icon: Icons.merge,
              title: called.isEmpty ? l10n.recordWentIntoOther : l10n.recordWentInto(called),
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
