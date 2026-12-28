// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bottom bar of the order editor: what the last save or confirmation answered, over the two ways to end the edit.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/bottom_action_bar.dart';
import '../standalone/line_asks.dart';
import 'order_editor_form.dart';

/// Save draft and Confirm, the main one last. Neither is offered before the order has a customer, nor while a save runs.
class OrderEditorActions extends StatelessWidget {
  const OrderEditorActions({super.key, required this.form, required this.onSave, required this.onConfirm});

  /// The state of the editor, listened to here.
  final OrderEditorForm form;
  final VoidCallback onSave;
  final VoidCallback onConfirm;

  @override
  Widget build(BuildContext context) => ListenableBuilder(listenable: form, builder: (context, _) => _bar(context));

  /// The bar as the form stands.
  Widget _bar(BuildContext context) {
    final l10n = context.l10n;
    final off = form.busy || (form.doc.subject == null && !form.oneTime.on);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (form.said case final said?)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.sm),
            child: Text(said, key: const ValueKey('order-said')),
          ),
        if (form.said != null) LeadToMissing(draft: form.doc, keyPrefix: 'order'),
        BottomActionBar(
          actions: [
            OutlinedButton(
              key: const ValueKey('order-save-draft'),
              onPressed: off ? null : onSave,
              child: Text(l10n.quoteSaveDraft, textAlign: TextAlign.center),
            ),
            FilledButton(
              key: const ValueKey('order-confirm-now'),
              onPressed: off ? null : onConfirm,
              child: Text(l10n.orderConfirm, textAlign: TextAlign.center),
            ),
          ],
        ),
      ],
    );
  }
}
