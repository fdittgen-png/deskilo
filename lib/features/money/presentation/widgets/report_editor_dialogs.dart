// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The report editor's two questions (#822), moved out of
// invoice_template_sheet.dart so the editor holds its state and layout
// only.
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/open_modal.dart';

/// Presets, a reset and an imported design REPLACE a document's bands:
/// true when the person agrees. For anything else that is replaced or
/// removed [title], [body] and [action] (the button) say what it is.
Future<bool> confirmReportReplace(
  BuildContext context, {
  String? title,
  String? body,
  String? action,
}) async {
  final l10n = context.l10n;
  final ok = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        title ?? l10n.reportDesignerReplaceTitle,
      ),
      content: Text(
        body ?? l10n.reportDesignerReplaceBody,
      ),
      actions: [
        TextButton(
          key: const ValueKey('report-editor-dialogs-cancel'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('report-designer-replace-confirm'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action ?? l10n.reportDesignerReplace),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// Leaving the editor with unsaved work: true when the person discards.
Future<bool> confirmReportDiscard(BuildContext context) async {
  final l10n = context.l10n;
  final leave = await showAppDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.reportDesignerDiscardTitle),
      content: Text(
        l10n.reportDesignerDiscardBody,
      ),
      actions: [
        TextButton(
          key: const ValueKey('report-designer-keep-editing'),
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(l10n.reportDesignerKeepEditing),
        ),
        FilledButton(
          key: const ValueKey('report-designer-discard'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.reportDesignerDiscard),
        ),
      ],
    ),
  );
  return leave ?? false;
}
