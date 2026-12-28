// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../domain/conversation_link.dart';
import '../../domain/messenger.dart';
import '../../providers/conversation_link_providers.dart';
import '../../providers/messenger_providers.dart';

/// Follows a link to one conversation (`?conversation=`, ConversationLink)
/// wherever the messenger shows it: the conversation opens
/// ([openAuthorized]) only once the source that holds it lists it for the
/// signed-in person; a link it does not list, or cannot be asked about,
/// says so and opens nothing. Each link is answered once, and only for the
/// account it was asked for.
mixin ConversationLinkFollowing<T extends ConsumerStatefulWidget>
    on ConsumerState<T> {
  ProviderSubscription<AsyncValue<UnifiedInbox>>? _linkWatch;
  String? _linkAnswered;

  /// The link whose installation is being looked for.
  String? _linkNamed;

  /// Opens the conversation its source authorized.
  void openAuthorized(InboxEntry entry);

  /// Stops waiting on a link's source.
  void stopFollowing() {
    _linkNamed = null;
    _linkWatch?.close();
    _linkWatch = null;
  }

  /// Waits for [raw]'s source to answer for the signed-in person, then
  /// opens the conversation or says why nothing opened — once per link.
  void followLink(String? raw) {
    stopFollowing();
    if (raw == null || raw == _linkAnswered) return;
    final link = ConversationLink.parse(raw);
    void answer(LinkVerdict verdict, InboxEntry? entry) {
      if (raw == _linkAnswered) return;
      _linkAnswered = raw;
      // The answer is the signed-in account's; another one opens nothing.
      final account = ref.read(authStateProvider).value;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        stopFollowing();
        if (!mounted || ref.read(authStateProvider).value != account) return;
        final l10n = context.l10n;
        switch (verdict) {
          case LinkVerdict.authorized:
            openAuthorized(entry!);
          case LinkVerdict.unreachable:
            AppSnack.error(context, l10n.conversationLinkUnreachable);
          case LinkVerdict.refused || LinkVerdict.pending:
            AppSnack.error(context, l10n.conversationLinkRefused);
        }
      });
    }

    if (link == null) return answer(LinkVerdict.refused, null);
    if (link.namesInstallation) return unawaited(_followNamed(raw, link, answer));
    _watchInbox(link, answer);
  }

  /// Finds the server of this device that is the installation [link] names, and follows the link there. A link to an
  /// installation the person does not use opens nothing.
  Future<void> _followNamed(String raw, ConversationLink link, void Function(LinkVerdict, InboxEntry?) answer) async {
    _linkNamed = raw;
    String? source;
    try {
      source = await readForTap(ref, conversationSourceProvider(link.source).future);
    } on Object catch (e, st) {
      TraceLogger.instance.warn('messages', 'the installation of a link was not found', error: e, stackTrace: st);
      if (mounted && _linkNamed == raw) answer(LinkVerdict.unreachable, null);
      return;
    }
    // Another link came, or the page went, while the server was looked for.
    if (!mounted || _linkNamed != raw) return;
    source == null ? answer(LinkVerdict.refused, null) : _watchInbox(link.at(source), answer);
  }

  /// Waits until the source of [link] says in the inbox whether the conversation is the person's.
  void _watchInbox(ConversationLink link, void Function(LinkVerdict, InboxEntry?) answer) {
    // the inbox kept on the device may be older than the conversation: it is read once more before the link is refused
    var readAgain = false;
    _linkWatch = ref.listenManual(messengerInboxProvider, (_, inbox) {
      final (verdict, entry) = switch (inbox) {
        AsyncData(:final value) => authorizeLink(value, link),
        AsyncError() => (LinkVerdict.unreachable, null), // #4414 kept: a verdict
        _ => (LinkVerdict.pending, null),
      };
      if (verdict == LinkVerdict.refused) {
        if (inbox.isLoading) return;
        if (!readAgain) {
          readAgain = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) readInboxAgain(ref);
          });
          return;
        }
      }
      if (verdict != LinkVerdict.pending) answer(verdict, entry);
    }, fireImmediately: true);
  }
}
