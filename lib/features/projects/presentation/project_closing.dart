// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Closing a project and opening it again, from the head of its page. Closing asks once and says what it means; while work
// is left to invoice it says how much, and leads to the choice of what goes on an invoice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/workspace_permission.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/project_refusal.dart';
import '../domain/project.dart';
import '../providers/project_providers.dart';
import 'project_words.dart';

/// "Close project", or "Reopen" on a closed one. Nothing for a person who may not change projects, and on a server that
/// does not say whether a project is closed.
class ProjectClosingButton extends ConsumerStatefulWidget {
  const ProjectClosingButton({super.key, required this.project, required this.enabled, required this.onInvoice});

  final Project project;

  /// Whether the project shown is the server's present one, and nothing else is being done with it.
  final bool enabled;

  /// Opens the choice of the work that goes on an invoice.
  final VoidCallback onInvoice;

  @override
  ConsumerState<ProjectClosingButton> createState() => _ProjectClosingButtonState();
}

/// Holds whether a change is under way.
class _ProjectClosingButtonState extends ConsumerState<ProjectClosingButton> {
  bool _busy = false;

  /// Closes the project once the person agreed. With work left to invoice nothing is changed: it says how much there is, and
  /// the person may go on to the choice.
  Future<void> _close() async {
    if (!await _confirmClosing(context) || !mounted) return;
    ProjectStaysOpen? open;
    await _change('close', (w) async => open = await ref.read(projectActionsProvider).close(w, widget.project.id));
    final left = open;
    if (left == null || !mounted) return;
    if (left.work.ready + left.work.inReview == 0) return _sayWaiting(left);
    if (await _askToInvoice(context, left) && mounted) widget.onInvoice();
  }

  /// Says that nothing but time of members or milestones without their acceptance keep the project open.
  Future<void> _sayWaiting(ProjectStaysOpen left) => showAppDialog<void>(
    context: context,
    builder: (context) => ProjectClosingDialog(
      title: context.l10n.projectsStaysOpen,
      body: _waitingTexts(context.l10n, left).join('\n\n'),
    ),
  );

  /// Opens the project again.
  Future<void> _reopen() =>
      _change('reopen', (w) => ref.read(projectActionsProvider).reopenProject(w, widget.project.id));

  /// Runs [act] once at a time and says a failure. The book is read again whatever came of it: somebody else may have been
  /// faster, and an answer that got lost may have been a yes.
  Future<void> _change(String what, Future<void> Function(String workspace) act) async {
    final w = ref.read(currentWorkspaceProvider).value?.id;
    if (w == null || _busy) return;
    setState(() => _busy = true);
    final l10n = context.l10n;
    try {
      final problem = await guardSave(
        domain: 'projects',
        message: 'project $what failed',
        action: () => act(w),
        problem: (e) => projectGone(e) ? l10n.projectsGone : projectFailureText(l10n, e),
      );
      if (!mounted) return;
      if (problem != null) AppSnack.error(context, problem);
      await savedTo(ref, const ['freelance_projects', 'project_entries']);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final mayChange = ref.watch(myPermissionsProvider).contains(WorkspacePermission.issueInvoices);
    if (!widget.project.knowsClosing || !mayChange) return const SizedBox.shrink();
    final ready = widget.enabled && !_busy;
    return widget.project.closed
        ? TextButton.icon(
            key: const ValueKey('project-reopen'),
            onPressed: ready ? _reopen : null,
            icon: const Icon(Icons.lock_open_outlined),
            label: Text(l10n.bankReopenConfirm),
          )
        : TextButton.icon(
            key: const ValueKey('project-close'),
            onPressed: ready ? _close : null,
            icon: const Icon(Icons.lock_outlined),
            label: Text(l10n.projectsClose),
          );
  }
}

/// Says what closing a project means and asks whether to do it; true when the person says so.
Future<bool> _confirmClosing(BuildContext context) {
  final l10n = context.l10n;
  return _ask(
    context,
    title: l10n.projectsCloseTitle,
    body: l10n.projectsCloseBody,
    confirmKey: const ValueKey('project-close-confirm'),
    confirm: l10n.projectsClose,
  );
}

/// What of [open] waits for somebody's word before it can be invoiced: members' time, and milestones with a price.
List<String> _waitingTexts(AppLocalizations l10n, ProjectStaysOpen open) => [
  if (open.work.awaiting > 0) l10n.projectOpenTime(open.work.awaiting),
  if (open.milestones > 0) l10n.projectMilestonesWait(open.milestones),
];

/// Says how much work is still [open], so that the project was not closed; true when the person goes on to invoice it.
Future<bool> _askToInvoice(BuildContext context, ProjectStaysOpen open) {
  final l10n = context.l10n;
  return _ask(
    context,
    title: l10n.projectsStaysOpen,
    body: [
      l10n.projectsOpenWork(open.work.ready, open.work.inReview),
      ..._waitingTexts(l10n, open),
    ].join('\n\n'),
    confirmKey: const ValueKey('project-close-invoice'),
    confirm: l10n.projectsInvoice,
  );
}

/// Asks [title] with [body]; true when the person presses the button named [confirm], false when they leave it.
Future<bool> _ask(
  BuildContext context, {
  required String title,
  required String body,
  required String confirm,
  required Key confirmKey,
}) async {
  final yes = await showAppDialog<bool>(
    context: context,
    builder: (_) => ProjectClosingDialog(title: title, body: body, confirm: confirm, confirmKey: confirmKey),
  );
  return yes ?? false;
}

/// What is asked or said while a project is being closed: a [title], a [body], the way on named [confirm], and Cancel;
/// without a way on, only the button that closes the words.
@visibleForTesting
class ProjectClosingDialog extends StatelessWidget {
  const ProjectClosingDialog({
    super.key,
    required this.title,
    required this.body,
    this.confirm,
    this.confirmKey,
  });

  final String title, body;

  /// The button that agrees; null when there is nothing to agree to.
  final String? confirm;

  /// The key of the button that agrees.
  final Key? confirmKey;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(title),
    content: Text(body),
    scrollable: true,
    actions: [
      TextButton(
        key: const ValueKey('project-close-cancel'),
        onPressed: () => Navigator.pop(context, false),
        child: Text(confirm == null ? context.l10n.commonClose : context.l10n.commonCancel),
      ),
      if (confirm case final agrees?)
        FilledButton(key: confirmKey, onPressed: () => Navigator.pop(context, true), child: Text(agrees)),
    ],
  );
}
