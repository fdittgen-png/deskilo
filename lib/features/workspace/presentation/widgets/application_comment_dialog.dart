// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/ui/form_kit.dart';

class ApplicationCommentDialog extends StatefulWidget {
  const ApplicationCommentDialog({super.key});
  @override
  State<ApplicationCommentDialog> createState() => _CommentState();
}

class _CommentState extends State<ApplicationCommentDialog> {
  final _comment = TextEditingController();
  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.memberRejectJoin),
      content: AppTextField(
        key: const ValueKey('application-decision-comment'),
        controller: _comment,
        label: l10n.applicationDecisionComment,
        maxLength: TextLimits.applicationComment,
        minLines: 2,
        maxLines: 5,
      ),
      actions: [
        TextButton(
          key: const ValueKey('application-comment-dialog-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('application-comment-dialog-member-reject-join'),
          onPressed: () => Navigator.of(context).pop(_comment.text.trim()),
          child: Text(l10n.memberRejectJoin),
        ),
      ],
    );
  }
}
