// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/member_note.dart';
import '../../providers/workspace_providers.dart';

/// The ONE send path for member notes: every surface — the conversation
/// thread, the broadcast dialog — funnels here, so error handling,
/// snacks and cache invalidation stay identical everywhere.
/// Returns true when the note went out.
Future<bool> sendMemberNoteGuarded(
  BuildContext context,
  WidgetRef ref, {
  required String? toMemberId,
  required String body,
  bool confirmWithSnack = true,
}) async {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  final trimmed = body.trim();
  if (workspace == null || trimmed.isEmpty) return false;
  try {
    await ref.read(workspaceRepositoryProvider).sendMemberNote(
          workspace.id,
          toMemberId: toMemberId,
          body: trimmed,
        );
  } on Object catch (e, st) {
    TraceLogger.instance
        .error('workspace', 'send member note failed', error: e, stackTrace: st);
    if (!context.mounted) return false;
    AppSnack.error(
      context,
      guardedFailureText(l10n, e, otherwise: l10n.workspaceGenericError),
      wayOut: refusalLinkOf(l10n, e),
    );
    return false;
  }
  ref.invalidate(myNotesProvider);
  if (!context.mounted) return true;
  if (confirmWithSnack) {
    AppSnack.info(
      context,
      l10n.memberNoteSent,
      replace: true,
    );
  }
  return true;
}

/// The ONE delete path (#523): asks for confirmation first, then
/// deletes and refreshes — the swipe, the sheet button and the
/// conversation long-press all share it.
Future<void> deleteMemberNoteGuarded(
  BuildContext context,
  WidgetRef ref,
  MemberNote note,
) async {
  final l10n = context.l10n;
  if (!await _confirmMemberNoteDelete(context)) return;
  if (!context.mounted) return;
  try {
    await ref.read(workspaceRepositoryProvider).deleteMemberNote(note.id);
  } on Object catch (e, st) {
    TraceLogger.instance.error('workspace', 'delete member note failed',
        error: e, stackTrace: st);
    if (!context.mounted) return;
    AppSnack.error(
      context,
      l10n.workspaceGenericError,
    );
    ref.invalidate(myNotesProvider);
    return;
  }
  ref.invalidate(myNotesProvider);
  if (!context.mounted) return;
  AppSnack.info(
    context,
    l10n.memberNoteDeleted,
    replace: true,
  );
}

/// Deleting is destructive: every path asks first.
Future<bool> _confirmMemberNoteDelete(BuildContext context) async {
  final l10n = context.l10n;
  final confirmed = await showAppDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: Text(l10n.memberNoteDelete),
      content: Text(l10n.memberNoteDeleteConfirm),
      actions: [
        TextButton(
          key: const ValueKey('member-note-actions-cancel'),
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('note-delete-confirm'),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l10n.memberNoteDelete),
        ),
      ],
    ),
  );
  return confirmed ?? false;
}
