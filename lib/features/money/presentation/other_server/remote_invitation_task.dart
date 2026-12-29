// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new invitation to a business on another server: its text and its code, shown this once. The text is a secret for one use.
// It stands in the memory of this page alone: no trace, no address and no saved state holds it, and it reaches the clipboard
// or another app only when the person presses the button.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/share/text_sharer.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_choice.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/remote_link_commands.dart';
import '../../providers/remote_link_providers.dart';
import 'remote_link_words.dart';

/// Makes an invitation under the request id it is given.
typedef MakeInvitation = Future<CommandOutcome<RemoteInvitation>> Function(RemoteLinkCommands commands, String requestId);

/// Opens the page of a new invitation of [workspaceId]; [make] is asked when the person presses the button. [hint] says
/// what the invitation is for.
Future<void> showRemoteInvitation(
  BuildContext context, {
  required String workspaceId,
  required String hint,
  required MakeInvitation make,
}) => showTask<void>(
  context,
  size: TaskSize.short,
  builder: (_) => _RemoteInvitationTask(workspaceId: workspaceId, hint: hint, make: make),
);

class _RemoteInvitationTask extends ConsumerStatefulWidget {
  const _RemoteInvitationTask({required this.workspaceId, required this.hint, required this.make});

  final String workspaceId;
  final String hint;
  final MakeInvitation make;

  @override
  ConsumerState<_RemoteInvitationTask> createState() => _RemoteInvitationTaskState();
}

class _RemoteInvitationTaskState extends ConsumerState<_RemoteInvitationTask> {
  /// One id for this page: pressed again after a lost answer, it makes no second invitation.
  final _requestId = newRequestId();
  RemoteInvitation? _made;
  String? _problem;
  bool _busy = false;

  /// Makes the invitation and keeps its text on this page.
  Future<void> _make() async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    final outcome = await widget.make(ref.read(remoteLinkCommandProvider), _requestId);
    if (!mounted) return;
    unawaited(savedTo(ref, const ['remote_link_invitations']));
    setState(() {
      _busy = false;
      _problem = remoteLinkProblem(context.l10n, outcome);
      if (outcome case CommandDone(:final value)) _made = value;
    });
  }

  /// Puts [text] on the clipboard, because the person asked.
  Future<void> _copy(String text) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (mounted) AppSnack.success(context, context.l10n.otherServerCopied);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final made = _made;
    final text = made?.text;
    final filming = ref.watch(recordingPrivacyProvider);
    return TaskChoice(
      key: const ValueKey('remote-invitation'),
      title: l10n.otherServerInvitation,
      help: HelpDot(l10n.otherServerInvitation, anchor: MoneyHelpAnchor.moneyOtherServerInvite),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (made == null) Text(widget.hint),
          if (made != null && text == null)
            Text(l10n.otherServerInvitationShown, key: const ValueKey('remote-invitation-shown')),
          if (made != null && text != null) ...[
            Text(
              l10n.otherServerInvitationOnce(personalFormatOf(context).dates(DateShape.date).format(made.expiresAt)),
              key: const ValueKey('remote-invitation-once'),
            ),
            const FormGap(),
            // whoever sees the text or the code can use it
            if (filming)
              Text(l10n.otherServerInvitationFilmed, key: const ValueKey('remote-invitation-filmed'))
            else ...[
            Center(
              child: Container(
                // a code is read as dark on light, whatever the theme
                color: Colors.white,
                padding: const EdgeInsets.all(AppSpacing.md),
                child: QrImageView(
                  key: const ValueKey('remote-invitation-code'),
                  data: text,
                  size: _codeSize,
                  semanticsLabel: l10n.otherServerCode,
                ),
              ),
            ),
            const FormGap(),
            Text(text, key: const ValueKey('remote-invitation-text'), style: Theme.of(context).textTheme.bodySmall),
            ],
            const FormGap.small(),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('remote-invitation-copy'),
                  onPressed: () => _copy(text),
                  icon: const Icon(Icons.copy_outlined),
                  label: Text(l10n.commonCopy),
                ),
                // sharing opens a sheet of the device with the text in it
                if (!filming) OutlinedButton.icon(
                  key: const ValueKey('remote-invitation-share'),
                  onPressed: () => ref.read(textSharerProvider)(text),
                  icon: const Icon(Icons.share_outlined),
                  label: Text(l10n.commonShare),
                ),
              ],
            ),
          ],
          if (_problem case final problem?) RemoteLinkProblem(problem, key: const ValueKey('remote-invitation-problem')),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('remote-invitation-close'),
          onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
          child: Text(made == null ? l10n.commonCancel : MaterialLocalizations.of(context).closeButtonLabel),
        ),
        if (made == null)
          FilledButton(
            key: const ValueKey('remote-invitation-make'),
            onPressed: _busy ? null : _make,
            child: Text(l10n.otherServerInvite),
          ),
      ],
    );
  }
}

/// The side of the code to scan.
const double _codeSize = 220;
