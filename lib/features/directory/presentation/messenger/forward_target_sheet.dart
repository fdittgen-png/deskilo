// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_peek.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../domain/messenger.dart';
import '../../providers/messenger_providers.dart';
import 'context_labels.dart';
import 'conversation_face.dart';

/// #1824 — where a message may be forwarded: the conversations the
/// forwarder takes part in on the same server, across contexts, each
/// named by its context. The sheet says beforehand what the forward
/// will tell the original conversation.
Future<InboxEntry?> pickForwardTarget(
  BuildContext context, {
  required String source,
  required MessageContextKind fromKind,
  required String fromContextId,
}) => showAppSheet<InboxEntry>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _ForwardTargetSheet(
    source: source,
    fromKind: fromKind,
    fromContextId: fromContextId,
  ),
);

class _ForwardTargetSheet extends ConsumerWidget {
  const _ForwardTargetSheet({
    required this.source,
    required this.fromKind,
    required this.fromContextId,
  });

  final String source;
  final MessageContextKind fromKind;
  final String fromContextId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final inbox = ref.watch(messengerInboxProvider);
    final servers = ref.watch(serverLabelsProvider).value ?? const {};
    return MeSheet(
      key: const ValueKey('forward-target-sheet'),
      title: l10n.messengerForwardTitle,
      about: Text(l10n.messengerForwardExplain),
      child: switch (inbox) {
        AsyncData(value: final value) => _targets(context, value, servers),
        AsyncError(:final error) => Align(
          alignment: Alignment.topCenter,
          heightFactor: 1,
          child: ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('forward-target-sheet-retry'),
            onRetry: () => ref.invalidate(messengerInboxProvider),
          ),
        ),
        _ => const LoadingView(),
      },
    );
  }

  Widget _targets(BuildContext context, UnifiedInbox inbox, Map<String, String> servers) {
    final l10n = context.l10n, t = MeTokens.of(context);
    final targets = forwardTargets(
      inbox.entries,
      source: source,
      fromKind: fromKind,
      fromContextId: fromContextId,
    );
    if (targets.isEmpty) {
      return MeNothing(
        key: const ValueKey('forward-no-targets'),
        icon: Icons.shortcut_rounded,
        text: l10n.messengerForwardNoTargets,
      );
    }
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.only(bottom: MeSpace.s4),
      children: [
        for (final target in targets)
          MeEntry(
            key: ValueKey('forward-target-${target.contextId}'),
            hue: switch (target.workspaceId) {
              final business? => t.sourceHueOf(business),
              null => null,
            },
            face: ConversationFace(kind: target.kind, title: target.title, business: target.workspaceId, here: target.source.isEmpty),
            title: target.title,
            lines: [Text(contextSubtitle(l10n, target, servers))],
            onTap: () => Navigator.of(context).pop(target),
          ),
      ],
    );
  }
}
