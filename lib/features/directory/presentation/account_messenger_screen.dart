// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/connected_installation_providers.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/page_measures.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../auth/providers/auth_providers.dart';
import '../domain/conversation_target.dart';
import '../domain/messenger.dart';
import '../providers/conversation_pane_providers.dart';
import '../providers/directory_providers.dart';
import 'account_messenger_sections.dart';
import 'account_thread.dart';
import 'directory_pages.dart';
import 'messenger/recipient_typeahead.dart';
import 'reachable_directory.dart';

/// Person-to-person messages, on this server and every connected one.
///
/// #1824 — no server picker: a person should not need to know where
/// someone is hosted. Every server answers the search and the
/// conversation list at once; a row names its server only when it is
/// not this one, and carries its unread count.
class AccountMessengerScreen extends ConsumerStatefulWidget {
  const AccountMessengerScreen({
    super.key,
    this.source = '',
    this.recipient,
    this.name = '',
    this.handOffTo,
  });
  final String source, name;
  final String? recipient;

  /// In the personal shell: the messenger this new discussion was started
  /// from. A person or group picked here opens there — in its pane, or as
  /// its focused thread — and this page returns to it (or goes to this
  /// path when it was opened directly).
  final String? handOffTo;
  @override
  ConsumerState<AccountMessengerScreen> createState() => _MessengerState();
}

class _MessengerState extends ConsumerState<AccountMessengerScreen> {
  // Typing suggests from the directory (RecipientTypeahead); the search
  // below runs on submit and also finds people I share no workspace with.
  String _query = '';
  String? _account;
  final _search = TextEditingController();
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final account = ref.watch(authStateProvider).value;
    final l = context.l10n;
    if (account == null) return const SizedBox.shrink();
    if (account != _account) {
      _account = account;
      _query = '';
      _search.clear();
    }
    if (widget.recipient != null) {
      return AccountThread(
        key: ValueKey((account, widget.source, widget.recipient)),
        source: widget.source,
        recipient: widget.recipient!,
        name: widget.name,
        account: account,
      );
    }
    final sources = ref.watch(connectedSourcesProvider).value ?? [];
    final servers = <String, String>{
      '': '',
      for (final s in sources) s.endpoint.url: s.endpoint.host,
    };
    final handOffTo = widget.handOffTo;
    void handOff(ConversationTarget target) {
      ref.read(conversationSelectionProvider.notifier).open(target);
      if (context.canPop()) {
        context.pop();
      } else if (handOffTo != null) {
        context.go(handOffTo);
      }
    }

    void openGroup(InboxEntry group) => handOff(InboxTarget(group));
    void open(
      String source,
      String recipient,
      String name, {
      String? conversation,
    }) => handOffTo != null
        ? handOff(PersonTarget(
            source: source,
            recipient: recipient,
            name: name,
            conversation: conversation,
          ))
        : accountThreadPage.open<void>(
      context,
      AccountThread(
        key: ValueKey((account, source, recipient)),
        source: source,
        recipient: recipient,
        name: name,
        account: account,
        conversation: conversation,
      ),
    );
    void submit(String value) => setState(() => _query = value);
    return MePage(
      key: const ValueKey('account-messenger'),
      title: handOffTo == null ? l.portalMessenger : l.newConversationTitle,
      moreKey: const ValueKey('account-messenger-more'),
      tools: [
        // who may find and write to me HERE is chosen per audience in Me › Who sees me, with a live preview; a linked
        // server keeps its own switch below, since that page speaks for this server only
        BoardTool.keyed(
          key: const ValueKey('portal-visibility-link'),
          icon: Icons.visibility_outlined,
          label: l.portalVisibilityLink,
          onPressed: () => context.go(Routes.meTabMe),
        ),
        BoardTool.keyed(
          key: const ValueKey('account-messenger-portal-connections'),
          icon: Icons.dns_outlined,
          label: l.portalConnections,
          onPressed: () => context.push(Routes.connections),
        ),
      ],
      narrowing: [
        Padding(
          padding: const EdgeInsets.fromLTRB(MeSpace.s4, MeSpace.s2, MeSpace.s4, MeSpace.s2),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: kFormColumnWidth),
              child: RecipientTypeahead(
                controller: _search,
                servers: servers,
                self: account,
                onOpen: open,
                onOpenGroup: handOffTo == null ? null : openGroup,
                onSearch: submit,
              ),
            ),
          ),
        ),
      ],
      child: ListView(
        padding: const EdgeInsets.only(bottom: MeSpace.s6),
        children: [
          // whoever was searched for stands before everybody one could write to
          if (_query.isNotEmpty)
            for (final server in servers.entries)
              ContactResults(
                key: ValueKey(('contacts', server.key, _query)),
                source: server.key,
                host: server.value,
                query: _query,
                onOpen: (id, name) => open(server.key, id, name),
              ),
          ReachableSection(
            servers: servers,
            self: account,
            onOpen: open,
            onOpenGroup: handOffTo == null ? null : openGroup,
          ),
          // opened from the messenger, the conversations there are stand beside this page or one step back
          if (handOffTo == null) ...[
            MeHeading(l.messengerContextAccount),
            for (final server in servers.entries)
              AccountConversationList(
                key: ValueKey(('conversations', server.key)),
                source: server.key,
                host: server.value,
                onOpen: (recipient, name, conversation) => open(
                  server.key,
                  recipient,
                  name,
                  conversation: conversation,
                ),
              ),
          ],
          for (final server in servers.entries)
            if (server.key.isNotEmpty)
              _AvailabilitySwitch(source: server.key, host: server.value),
        ],
      ),
    );
  }
}

/// "Let users find and message my account", per server: the setting
/// lives on each server, so each one is its own switch — named by its
/// server when it is not this one.
class _AvailabilitySwitch extends ConsumerWidget {
  const _AvailabilitySwitch({required this.source, required this.host});
  final String source, host;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final available = ref.watch(contactAvailabilityProvider(source: source));
    return SwitchListTile(
      key: ValueKey('availability-$source'),
      value: available.value ?? false,
      title: Text(l.portalAvailable),
      subtitle: host.isEmpty
          ? null
          : Text(l.messengerOnServer(host)),
      onChanged: available.hasValue
          ? (value) async {
              final ok = await runGuarded(
                context,
                domain: 'messages',
                message: 'save account availability failed',
                errorText:
                    l.portalActionFailed,
                action: () => ref
                    .read(accountContactActionsProvider(source: source))
                    .setAvailability(value: value),
              );
              if (ok && context.mounted) {
                ref.invalidate(contactAvailabilityProvider(source: source));
              }
            }
          : null,
    );
  }
}
