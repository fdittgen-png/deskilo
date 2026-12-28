// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A group conversation and its WhatsApp group: the way there for those the group is meant for, and the choice for its administrator.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../application/whatsapp_group_commands.dart';
import '../../domain/whatsapp_group.dart';
import '../../domain/whatsapp_group_refusal.dart';
import '../../providers/whatsapp_group_providers.dart';
import 'whatsapp_group_actions.dart';
import 'whatsapp_send_sheet.dart';

/// The button that takes the conversation called [title] to its WhatsApp group; nothing where there is none for the person.
class ConversationWhatsappWay extends ConsumerWidget {
  const ConversationWhatsappWay({super.key, required this.workspaceId, required this.conversationId, required this.title, required this.newest, required this.link});

  final String workspaceId;
  final String conversationId;
  final String title;

  /// The ids of the last messages that have words of a person, the newest first.
  final List<String> newest;

  /// The way back to the conversation, asked for when the sheet opens; empty when nobody can say it.
  final Future<String> Function(WidgetRef ref) link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(conversationWhatsappProvider(conversationId)).value?.group;
    if (group == null) return const SizedBox.shrink();
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        child: TextButton.icon(
          key: const ValueKey('conversation-whatsapp-group'),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(context.l10n.whatsappHandoverGoOn),
          onPressed: () async {
            final back = await link(ref);
            if (!context.mounted) return;
            await showWhatsappSendSheet(
              context,
              (workspaceId: workspaceId, groups: [group], about: title, link: back),
              messages: (conversationId: conversationId, newest: newest),
            );
          },
        ),
      ),
    );
  }
}

/// The choice of the WhatsApp group in the details of a conversation, for whoever may choose it.
class ConversationWhatsappChoice extends ConsumerWidget {
  const ConversationWhatsappChoice({super.key, required this.conversationId});

  final String conversationId;

  /// Ties the conversation to [groupId], or to none, and says why it was refused.
  Future<void> _tie(BuildContext context, WidgetRef ref, String? groupId, String? seen) async {
    final l10n = context.l10n;
    await WhatsappGroupActions(context, ref, '').run(
      'WhatsApp group of a conversation not changed',
      () => ref.read(whatsappGroupCommandsProvider).tieConversation(conversationId, groupId: groupId, seen: seen),
      refusal: (problem) => problem == WhatsappGroupProblem.listChanged ? l10n.whatsappTieMoved : l10n.whatsappGroupNotForYou,
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(conversationWhatsappProvider(conversationId));
    if (read case AsyncError(:final error) when !read.hasValue) {
      return ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('conversation-whatsapp-again'),
        onRetry: () => ref.invalidate(conversationWhatsappProvider(conversationId)),
      );
    }
    final now = read.value;
    if (now == null || !now.mayTie) return const SizedBox.shrink();
    final tied = now.tied;
    final off = tied != null && !tied.inUse;
    final groups = <WhatsappAudienceChoice>[
      ...now.choices,
      if (tied != null && !now.choices.any((choice) => choice.id == tied.id)) (id: tied.id, name: tied.name),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
      child: AppDropdownField<String>(
        key: ValueKey('conversation-whatsapp-choice-${tied?.id}'), // recorder-key: the choice as it is saved
        label: l10n.whatsappTieLabel,
        helper: off ? l10n.whatsappTieOff : l10n.whatsappTieHint,
        value: tied?.id ?? '',
        items: [
          ('', l10n.whatsappTieNone),
          for (final group in groups) (group.id, group.name),
        ],
        onChanged: (id) => _tie(context, ref, id == null || id.isEmpty ? null : id, tied?.id),
      ),
    );
  }
}
