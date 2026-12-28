// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The inviting side looks at the other business and agrees, to a new connection or to new keys. What is agreed to is what
// stands on the page: its fingerprint goes along, and when the other business says something else by now, nothing is agreed,
// the page shows the new card and names what is different.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/remote_link_commands.dart' show remoteCardChanged;
import '../../providers/remote_link_providers.dart';
import 'remote_link_words.dart';

/// Shows who [link] of [workspaceId] is with, to agree to when [mayAgree].
Future<void> showAgreeRemoteLink(
  BuildContext context, {
  required String workspaceId,
  required RemoteLink link,
  required bool mayAgree,
}) => showTask<void>(
  context,
  size: TaskSize.short,
  sessionKey: ('remote-link-agree', link.id),
  builder: (_) => _AgreeTask(workspaceId: workspaceId, link: link, mayAgree: mayAgree),
);

class _AgreeTask extends ConsumerStatefulWidget {
  const _AgreeTask({required this.workspaceId, required this.link, required this.mayAgree});

  final String workspaceId;
  final RemoteLink link;
  final bool mayAgree;

  @override
  ConsumerState<_AgreeTask> createState() => _AgreeTaskState();
}

class _AgreeTaskState extends ConsumerState<_AgreeTask> {
  /// What the page shows. It changes only with a sentence that says so, never under the eyes of the reader.
  late RemoteLink _shown = widget.link;
  String? _problem;
  List<String> _changed = const [];
  bool _busy = false;

  /// Agrees to what is shown.
  Future<void> _agree() async {
    setState(() {
      _busy = true;
      _problem = null;
      _changed = const [];
    });
    final outcome = await ref.read(remoteLinkCommandProvider).agree(_shown.id, _shown.toAgree.seen ?? '');
    if (!mounted) return;
    if (outcome is CommandDone<void>) {
      unawaited(savedTo(ref, const ['remote_business_links']));
      TaskSession.maybeOf(context)?.completed();
      await Navigator.of(context).maybePop();
      return;
    }
    final problem = remoteLinkProblem(context.l10n, outcome);
    if (outcome case CommandRefused(:final refusal) when remoteCardChanged(refusal)) await _lookAgain();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _problem = problem;
    });
  }

  /// Reads the connection again and notes what the other business says differently now.
  Future<void> _lookAgain() async {
    final outcome = await ref.read(remoteLinkCommandProvider).read(widget.workspaceId);
    // not read: the refusal before it is said on the page, and the person can press again
    if (outcome is! CommandDone<RemoteLinks> || !mounted) return;
    unawaited(savedTo(ref, const ['remote_business_links']));
    final now = outcome.value.links.where((l) => l.id == _shown.id).firstOrNull;
    if (now == null || !mounted) return;
    _changed = changedDetails(context.l10n, _shown.toAgree.business, now.toAgree.business);
    _shown = now;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final renewal = _shown.renewal;
    return TaskChoice(
      key: const ValueKey('remote-link-agree-task'),
      title: l10n.otherServerLook,
      help: HelpDot(l10n.otherServerLook, anchor: MoneyHelpAnchor.moneyOtherServerAgree),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          OtherBusinessCard(
            business: _shown.toAgree.business,
            oldServer: renewal != null && renewal.waitsForUs && renewal.serverChanged ? _shown.business.server : null,
          ),
          if (!widget.mayAgree) ...[
            const FormGap.small(),
            Text(l10n.otherServerOnlyAdmin, key: const ValueKey('remote-link-only-admin')),
          ],
          if (_problem case final problem?) RemoteLinkProblem(problem, key: const ValueKey('remote-link-agree-problem')),
          if (_changed.isNotEmpty)
            Text(l10n.otherServerChanged(_changed.join(', ')), key: const ValueKey('remote-link-changed')),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('remote-link-agree-close'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(widget.mayAgree ? l10n.commonCancel : MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (widget.mayAgree)
          FilledButton(
            key: const ValueKey('remote-link-agree'),
            onPressed: _busy ? null : _agree,
            child: Text(l10n.otherServerAgree),
          ),
      ],
    );
  }
}
