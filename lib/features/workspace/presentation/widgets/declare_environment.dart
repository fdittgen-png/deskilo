// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Declaring a business real, or a test again: the one act behind the switch in the settings and behind "Go live".
//
// Saying "this is not real" is always safe and asks nothing. Declaring it real is a statement that the invoices leaving it
// are owed, so it is confirmed, and the question says what stops happening. A second press while the first is on its way
// does nothing. A refusal is told in its own words. Without an answer the business may be real all the same, so nobody is
// told that nothing was saved. Whatever was answered, the business is read again: only its row says which side it is on.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/write_may_be_saved.dart';
import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/refusal_action.dart';
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/environment_change.dart';
import '../../domain/workspace.dart';
import '../../providers/workspace_providers.dart';

/// Declares [workspace] to be [environment], from the page [ref] belongs to.
Future<void> declareEnvironment(
  WidgetRef ref,
  Workspace workspace,
  WorkspaceEnvironment environment,
) {
  final context = ref.context;
  final change = ref.read(environmentChangeProvider(workspace.id).notifier);
  // Taken now: the page may be left while the answer is on its way, and the business is read again all the same.
  final scope = ProviderScope.containerOf(context, listen: false);
  final written = SavedTables(ref, const ['workspaces']);
  return change.once(() async {
    if (environment.isProduction && !await _confirmReal(context)) return;
    if (!context.mounted) return;
    final l10n = context.l10n;
    RefusalAction? wayOut;
    final problem = await guardSave(
      domain: 'workspace',
      message: 'workspace environment change failed',
      action: () => change.write(environment),
      problem: (e) {
        if (writeMayBeSaved(e)) return l10n.failureServerNoAnswer;
        if (!isTransientNetworkFailure(e)) wayOut = refusalLinkOf(l10n, e);
        return guardedFailureText(
          l10n,
          e,
          otherwise: causeUnknown(l10n, l10n.kitCommitFailed),
        );
      },
    );
    if (context.mounted) {
      problem == null
          ? AppSnack.success(context, l10n.environmentSaved)
          : AppSnack.error(context, problem, wayOut: wayOut);
    }
    // Until the business is read its old side is on the page: another press would declare it a second time.
    await written.refresh();
    await guardRead(
      domain: 'workspace',
      message: 'the business was not read again after its change',
      read: () => scope.read(currentWorkspaceProvider.future),
      fallback: (_) => null,
    );
  });
}

Future<bool> _confirmReal(BuildContext context) async =>
    await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        key: const ValueKey('workspace-environment-confirm'),
        title: Text(context.l10n.environmentProdConfirmTitle),
        content: Text(context.l10n.environmentProdConfirmBody),
        actions: [
          TextButton(
            key: const ValueKey('environment-tile-cancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(context.l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('workspace-environment-confirm-yes'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(context.l10n.environmentProdConfirmAction),
          ),
        ],
      ),
    ) ??
    false;
