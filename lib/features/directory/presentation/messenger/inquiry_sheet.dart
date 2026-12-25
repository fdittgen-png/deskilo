// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/copy_value.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/messenger.dart';
import '../../domain/public_workspace.dart';
import '../../providers/messenger_providers.dart';
import '../directory_pages.dart';
import 'context_thread_screen.dart';
import 'refusal_text.dart';

/// #1824 — "Write to the hosts" on a published space page.
///
/// The person sees WHO will read the message before writing it: the
/// space's owners and the admins who agreed to be its public contacts
/// (`space_host_roster`). The message opens an inquiry — a conversation
/// addressed to the space, not to one admin's private inbox — and the
/// sheet continues into its thread.
///
/// #3554 — opened from one of the business's services ([about]), the first
/// message names that service, and only its name: its price, duration and
/// tax can change before the business answers. The person edits it or not,
/// and the send button names the business it goes to. When nobody can
/// receive it, the sheet gives the business's published e-mail or phone, or
/// says it cannot be written to from here.
Future<void> showInquirySheet(
  BuildContext context,
  PublicWorkspace workspace, {
  PublicService? about,
}) async {
  final inquiry = await showTask<String>(
    context,
    size: TaskSize.standard,
    builder: (_) => _InquirySheet(workspace: workspace, about: about),
  );
  if (inquiry == null || !context.mounted) return;
  final l10n = context.l10n;
  await contextThreadPage.open<void>(
    context,
    ContextThreadScreen(
      kind: MessageContextKind.inquiryOut,
      contextId: inquiry,
      title: workspace.name,
      subtitle: l10n.messengerContextInquiryOut(workspace.name),
      source: workspace.source,
      business: workspace.id,
    ),
  );
}

class _InquirySheet extends ConsumerStatefulWidget {
  const _InquirySheet({required this.workspace, this.about});

  final PublicWorkspace workspace;
  final PublicService? about;

  @override
  ConsumerState<_InquirySheet> createState() => _InquirySheetState();
}

class _InquirySheetState extends ConsumerState<_InquirySheet> {
  final _body = TextEditingController();
  bool _busy = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final about = widget.about;
    if (about != null && _body.text.isEmpty) {
      _body.text = context.l10n.placeInquiryAbout(about.name);
    }
  }

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  String get _source => widget.workspace.source;

  Future<void> _send() async {
    final text = _body.text.trim();
    if (_busy || text.isEmpty) return;
    final l10n = context.l10n;
    setState(() => _busy = true);
    String? inquiry;
    final ok = await runMessenger(
      context,
      message: 'start inquiry failed',
      errorText:
          l10n.applicationReplyFailed,
      action: () async {
        inquiry = await ref
            .read(messengerActionsProvider(source: _source))
            .startInquiry(widget.workspace.id, text);
      },
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) {
      ref.invalidate(messengerInboxProvider);
      Navigator.of(context).pop(inquiry);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = hostRosterProvider(widget.workspace.id, source: _source);
    final roster = ref.watch(provider);
    final hosts = roster.value ?? const <HostRosterEntry>[], name = widget.workspace.name;
    final hue = MeTokens.of(context).sourceHueOf(widget.workspace.id);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: MeSheet(
        key: const ValueKey('inquiry-sheet'),
        title: l10n.messengerWriteToHosts,
        face: MeFace.business(name, hue: hue),
        about: Text(name),
        closeKey: const ValueKey('inquiry-sheet-close'),
        button: hosts.isEmpty ? null : _message(l10n),
        child: switch (roster) {
          AsyncData() when hosts.isEmpty => _NoHosts(
            workspace: widget.workspace,
          ),
          AsyncData() => ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.lg,
                  0,
                  AppSpacing.lg,
                  AppSpacing.sm,
                ),
                child: Text(l10n.messengerHostsIntro),
              ),
              for (final (i, host) in hosts.indexed)
                MeEntry(
                  key: ValueKey('inquiry-host-$i'),
                  title: host.name,
                  hue: hue,
                  face: MeFace.person(host.name),
                  lines: [
                    Text(host.isOwner ? l10n.portalOwner : l10n.portalAdmin),
                  ],
                ),
            ],
          ),
          AsyncError(:final error) => ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('inquiry-roster-retry'),
            onRetry: () => ref.invalidate(provider),
          ),
          _ => const LoadingView(),
        },
      ),
    );
  }

  /// What is written, and the button that names whom it goes to.
  Widget _message(AppLocalizations l10n) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: AppSpacing.sm,
    children: [
      TextField(
        key: const ValueKey('inquiry-body'),
        controller: _body,
        enabled: !_busy,
        maxLength: MessengerRules.maxBody,
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(labelText: l10n.memberNoteHint),
      ),
      FilledButton.icon(
        key: const ValueKey('inquiry-send'),
        onPressed: _busy ? null : _send,
        icon: const Icon(Icons.send_outlined),
        label: Text(l10n.placeInquirySendTo(widget.workspace.name)),
      ),
    ],
  );
}

/// #3554 — nobody answers messages for the business now: its published
/// e-mail or phone, or that it cannot be written to from here.
class _NoHosts extends StatelessWidget {
  const _NoHosts({required this.workspace});

  final PublicWorkspace workspace;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final reach = [
      for (final field in ['email', 'phone'])
        if (workspace.text(field).trim() case final value
            when value.isNotEmpty)
          value,
    ];
    return Padding(
      key: const ValueKey('inquiry-no-hosts'),
      padding: AppSpacing.lgAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        spacing: AppSpacing.sm,
        children: [
          Text(l10n.messengerHostsNone),
          if (reach.isEmpty)
            Text(
              l10n.placeInquiryNoWay,
              key: const ValueKey('inquiry-no-way'),
            )
          else ...[
            Text(l10n.placeInquiryReachOtherwise),
            for (final (i, value) in reach.indexed)
              CopyValue(
                value: value,
                child: SelectableText(
                  value,
                  key: ValueKey('inquiry-reach-$i'),
                ),
              ),
          ],
        ],
      ),
    );
  }
}
