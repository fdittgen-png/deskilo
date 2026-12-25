// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2211 -- Me › Messages: the first messages of people outside the ones the person chose to be reachable by wait here, over
// the conversations, as a date waits in the calendar until it is answered. Accept makes a conversation of one, Ignore hides
// it without telling the sender, Block ends all contact besides.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/ui/me_kit/me_entry.dart';
import '../../../../core/ui/me_kit/me_face.dart';
import '../../../../core/ui/me_kit/me_says.dart';
import '../../../../core/ui/me_kit/me_tokens.dart';
import '../../../../core/ui/private_value.dart';
import '../../providers/blocks_providers.dart';
import '../../providers/messenger_providers.dart';
import 'block_person.dart';

class MessageRequests extends ConsumerWidget {
  const MessageRequests({super.key});

  Future<void> _answer(BuildContext context, WidgetRef ref, String conversation, {required bool accept}) async {
    final ok = await runGuarded(
      context,
      domain: 'messages',
      message: 'message request answer failed',
      action: () => ref.read(messengerActionsProvider()).respondToMessageRequest(conversation, accept: accept),
    );
    if (!ok) return;
    ref
      ..invalidate(messageRequestsProvider)
      ..invalidate(messengerInboxProvider);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, t = MeTokens.of(context), text = Theme.of(context).textTheme;
    final requests = ref.watch(messageRequestsProvider).value ?? const [];
    if (requests.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('message-requests'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.messageRequestsTitle),
        Padding(
          padding: const EdgeInsets.only(left: MeSpace.s4, right: MeSpace.s4, bottom: MeSpace.s1),
          child: Text(l10n.messageRequestsHint, style: text.bodySmall?.copyWith(color: t.secondaryText)),
        ),
        for (final request in requests)
          MeEntry(
            key: ValueKey('request-${request.conversationId}'),
            title: request.name.isEmpty ? request.userId : request.name,
            standing: MeStanding.waiting,
            open: true,
            face: MeFace.person(request.name.isEmpty ? request.userId : request.name),
            lines: [
              // #2552 -- the words of a request are private, as in the list
              PrivateValue(
                onlyWhereOffered: true,
                inLine: true,
                revealKey: ValueKey('request-body-reveal-${request.conversationId}'),
                child: Text(
                  request.body,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: t.text),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: MeSpace.s2),
                child: Wrap(
                  spacing: MeSpace.s2,
                  children: [
                    FilledButton(
                      key: ValueKey('request-accept-${request.conversationId}'),
                      onPressed: () => unawaited(_answer(context, ref, request.conversationId, accept: true)),
                      child: Text(l10n.requestAccept),
                    ),
                    TextButton(
                      key: ValueKey('request-ignore-${request.conversationId}'),
                      onPressed: () => unawaited(_answer(context, ref, request.conversationId, accept: false)),
                      child: Text(l10n.requestIgnore),
                    ),
                    TextButton(
                      key: ValueKey('request-block-${request.conversationId}'),
                      onPressed: () async {
                        final blocked = await confirmAndBlock(
                          context,
                          ref,
                          source: '',
                          peer: request.userId,
                          name: request.name.isEmpty ? request.userId : request.name,
                        );
                        if (blocked && context.mounted) {
                          await _answer(context, ref, request.conversationId, accept: false);
                        }
                      },
                      child: Text(l10n.requestBlock),
                    ),
                  ],
                ),
              ),
            ],
          ),
      ],
    );
  }
}
