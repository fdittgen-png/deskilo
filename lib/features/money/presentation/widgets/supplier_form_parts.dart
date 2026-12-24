// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the supplier form is drawn in: the title, the fields in a scroll, Cancel and Save under them.
// The form itself, its fields and its save step are in supplier_dialogs.dart.
import 'package:flutter/material.dart';

import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_submit_keys.dart';

/// The supplier form in its task: [title], then [children] in a scroll, and Cancel and Save under them,
/// in view whatever the length of the form. Save and the keyboard's submit run [onSubmit]; neither answers
/// while [busy]. Cancel leaves through the task, which asks before typed work is left.
class SupplierFormFrame extends StatelessWidget {
  const SupplierFormFrame({
    super.key,
    required this.title,
    required this.children,
    required this.busy,
    required this.onSubmit,
    this.submitLabel,
  });

  /// The words of the button; null: Save.
  final String? submitLabel;

  final String title;
  final List<Widget> children;
  final bool busy;
  final Future<void> Function() onSubmit;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    // The keyboard when it is up, otherwise the system navigation bar.
    final bottom = media.viewInsets.bottom > 0 ? media.viewInsets.bottom : media.viewPadding.bottom;
    return FormSubmitKeys(
      onSubmit: onSubmit,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xl,
                  top: AppSpacing.xl,
                  right: AppSpacing.xl,
                  bottom: AppSpacing.md,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleMedium),
                    const FormGap(),
                    ...children,
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(
                left: AppSpacing.xl,
                right: AppSpacing.xl,
                bottom: AppSpacing.lg,
              ),
              // Side by side while they fit; stacked when they do not.
              child: OverflowBar(
                alignment: MainAxisAlignment.end,
                spacing: AppSpacing.sm,
                overflowSpacing: AppSpacing.sm,
                overflowAlignment: OverflowBarAlignment.end,
                overflowDirection: VerticalDirection.up,
                children: [
                  TextButton(
                    key: const ValueKey('supplier-cancel'),
                    onPressed: busy ? null : () => Navigator.of(context).maybePop(),
                    child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
                  ),
                  FilledButton(
                    key: const ValueKey('supplier-save'),
                    onPressed: busy ? null : onSubmit,
                    child: Text(submitLabel ?? MaterialLocalizations.of(context).saveButtonLabel),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
