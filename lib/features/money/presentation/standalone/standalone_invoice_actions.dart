// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two buttons below an invoice written free.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';

/// Check and issue; a callback that is null leaves its button switched off.
class StandaloneInvoiceActions extends StatelessWidget {
  const StandaloneInvoiceActions({super.key, required this.onCheck, required this.onIssue});

  final VoidCallback? onCheck;
  final VoidCallback? onIssue;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: OutlinedButton(
          key: const ValueKey('standalone-check'),
          onPressed: onCheck,
          child: Text(context.l10n.standaloneInvoicePreview),
        ),
      ),
      const SizedBox(width: AppSpacing.md),
      Expanded(
        child: FilledButton(
          key: const ValueKey('standalone-issue'),
          onPressed: onIssue,
          child: Text(context.l10n.standaloneInvoiceIssue),
        ),
      ),
    ],
  );
}
