// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';

/// Asked before the joining code of a business is changed: it says what stops working with [code], and answers true when
/// the person goes on.
class CodeChangeQuestion extends StatelessWidget {
  const CodeChangeQuestion({super.key, required this.code});

  /// The code that holds now.
  final String code;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.workspaceCodeEdit),
      content: Text(l10n.workspaceCodeChangeEnds(code)),
      actions: [
        TextButton(
          key: const ValueKey('workspace-code-change-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('workspace-code-change-go'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.workspaceCodeEdit),
        ),
      ],
    );
  }
}
