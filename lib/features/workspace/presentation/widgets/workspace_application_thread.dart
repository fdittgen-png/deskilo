// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/workspace_application.dart';
import '../../providers/workspace_application_providers.dart';

class WorkspaceApplicationThread extends ConsumerStatefulWidget {
  const WorkspaceApplicationThread({
    super.key,
    required this.application,
    required this.account,
  });
  final WorkspaceApplication application;
  final String account;
  @override
  ConsumerState<WorkspaceApplicationThread> createState() => _ThreadState();
}

class _ThreadState extends ConsumerState<WorkspaceApplicationThread> {
  final _body = TextEditingController();
  final _pages = <ApplicationCursor>[];
  bool _sending = false;
  Timer? _refresh;
  @override
  void initState() {
    super.initState();
    // Private admission threads are RPC-only, not a broadly readable table.
    // Refresh only this visible thread; no account-wide background polling.
    _refresh = Timer.periodic(_threadRefresh, (_) {
      if (_pages.isEmpty &&
          ref.read(authStateProvider).value == widget.account) {
        ref
          ..invalidate(
          workspaceApplicationThreadProvider(widget.application.id),
        )
          ..invalidate(workspaceApplicationsProvider);
      }
    });
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _body.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_sending ||
        _body.text.trim().isEmpty ||
        ref.read(authStateProvider).value != widget.account) {
      return;
    }
    final l10n = context.l10n;
    setState(() => _sending = true);
    final sent = await runGuarded(
      context,
      domain: 'workspace',
      message: 'application reply failed',
      errorText:
          l10n.applicationReplyFailed,
      action: () => ref
          .read(applicationRepliesProvider)
          .send(
            widget.application.id,
            _body.text,
            expectedAccount: widget.account,
          ),
    );
    if (!mounted || ref.read(authStateProvider).value != widget.account) return;
    setState(() {
      _sending = false;
      if (sent) {
        _body.clear();
        _pages.clear();
      }
    });
    if (sent) {
      ref.invalidate(workspaceApplicationThreadProvider(widget.application.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(authStateProvider).value != widget.account) {
      return const SizedBox.shrink();
    }
    final l10n = context.l10n;
    final provider = workspaceApplicationThreadProvider(
      widget.application.id,
      before: _pages.lastOrNull,
    );
    final thread = ref.watch(provider);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .8,
        child: Column(
          children: [
            ListTile(
              title: Text(widget.application.workspaceName),
              trailing: IconButton(
                key: const ValueKey('workspace-application-thread-close'),
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close),
              ),
            ),
            Expanded(
              child: switch (thread) {
                AsyncData(value: final rows) => ListView(
                  padding: AppSpacing.mdAll,
                  children: [
                    if (rows.isEmpty)
                      Text(l10n.applicationNoMessages),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          key: const ValueKey('workspace-application-thread-chevron-left'),
                          tooltip: MaterialLocalizations.of(context)
                              .previousPageTooltip,
                          onPressed: rows.length < 50
                              ? null
                              : () => setState(
                                  () => _pages.add(rows.last.cursor),
                                ),
                          icon: const Icon(Icons.chevron_left),
                        ),
                        IconButton(
                          key: const ValueKey('workspace-application-thread-chevron-right'),
                          tooltip: MaterialLocalizations.of(context)
                              .nextPageTooltip,
                          onPressed: _pages.isEmpty
                              ? null
                              : () => setState(_pages.removeLast),
                          icon: const Icon(Icons.chevron_right),
                        ),
                      ],
                    ),
                    for (final message in rows.reversed)
                      Card(
                        color: message.isMine
                            ? Theme.of(context).colorScheme.secondaryContainer
                            : null,
                        child: Padding(
                          padding: AppSpacing.mdAll,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                message.authorName.isEmpty
                                    ? (l10n.conversationUnknownMember)
                                    : message.authorName,
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              if (message.knownKind !=
                                  ApplicationMessageKind.discussion)
                                Text(
                                  message.knownKind ==
                                          ApplicationMessageKind.accepted
                                      ? (l10n.applicationAcceptedVote)
                                      : (l10n.applicationRefusedVote),
                                ),
                              if (message.body.isNotEmpty)
                                SelectableText(message.body),
                              Text(
                                appFormatOf(context).dates(DateShape.date).format(appFormatOf(context).wall(message.createdAt)),
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
                AsyncError(:final error) => Center(
                  child: ReadFailureBanner(
                    error: error,
                    retryKey: const ValueKey('workspace-application-thread-retry'),
                    onRetry: () => ref.invalidate(provider),
                  ),
                ),
                _ => const LoadingView(),
              },
            ),
            Padding(
              padding: AppSpacing.mdAll,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _body,
                      enabled: !_sending,
                      maxLength: TextLimits.applicationMessage,
                      minLines: 1,
                      maxLines: 3,
                      key: const ValueKey('application-reply'),
                      decoration: InputDecoration(
                        labelText: l10n.memberNoteHint,
                      ),
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('workspace-application-thread-member-note-send'),
                    onPressed: _sending ? null : _send,
                    tooltip: l10n.memberNoteSend,
                    icon: const Icon(Icons.send_outlined),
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

/// How often the open admission thread is read again while it is on screen.
const Duration _threadRefresh = Duration(seconds: 15);
