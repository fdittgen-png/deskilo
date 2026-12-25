// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../domain/account_rows_from_json.dart';
import '../providers/directory_providers.dart';

/// #1824 — the account messenger's two lists, ONE SERVER each, so every
/// server pages on its own: a long list on one never hides the other.
/// A row names its server only when it is not this one.

/// People found on one server.
class ContactResults extends ConsumerStatefulWidget {
  const ContactResults({
    super.key,
    required this.source,
    required this.host,
    required this.query,
    required this.onOpen,
  });
  final String source, host, query;
  final void Function(String id, String name) onOpen;
  @override
  ConsumerState<ContactResults> createState() => _ContactResultsState();
}

class _ContactResultsState extends ConsumerState<ContactResults> {
  final _pages = <String>[];

  Widget _person(BuildContext context, AccountPersonRow person) {
    final (:id, :name) = (id: person.id, name: person.name);
    return MeEntry(
      key: ValueKey('account-messenger-person-$id'),
      face: MeFace.person(name),
      title: name,
      lines: [if (widget.host.isNotEmpty) Text(context.l10n.messengerOnServer(widget.host))],
      onTap: () => widget.onOpen(id, name),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = accountContactsProvider(
      widget.query,
      source: widget.source,
      before: _pages.lastOrNull,
    );
    return switch (ref.watch(provider)) {
      AsyncData(value: final people) => Column(
        children: [
          MeColumns(children: [for (final person in people) _person(context, person)]),
          if (people.length == 50)
            TextButton(
              key: const ValueKey('account-messenger-sections-text-button'),
              onPressed: () =>
                  setState(() => _pages.add(people.last.id)),
              child: Text(MaterialLocalizations.of(context).nextPageTooltip),
            ),
          if (_pages.isNotEmpty)
            TextButton(
              key: const ValueKey('account-messenger-sections-text-button-2'),
              onPressed: () => setState(_pages.removeLast),
              child: Text(
                MaterialLocalizations.of(context).previousPageTooltip,
              ),
            ),
        ],
      ),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('account-messenger-sections-portal-source-unavailable'),
        onRetry: () => ref.invalidate(provider),
      ),
      _ => const LoadingView(),
    };
  }
}

/// My account conversations on one server, with their unread counts.
class AccountConversationList extends ConsumerStatefulWidget {
  const AccountConversationList({
    super.key,
    required this.source,
    required this.host,
    required this.onOpen,
  });
  final String source, host;
  final void Function(String recipient, String name, String conversation)
  onOpen;
  @override
  ConsumerState<AccountConversationList> createState() =>
      _AccountConversationListState();
}

class _AccountConversationListState
    extends ConsumerState<AccountConversationList> {
  final _pages = <({DateTime at, String id})>[];

  /// One conversation: its unread count, and its server when not this one.
  Widget _row(BuildContext context, AccountConversationRow conversation) {
    final id = conversation.id, name = conversation.name, unread = conversation.unread;
    final recipient = conversation.recipient;
    return MeEntry(
      key: ValueKey('account-conversation-$id'),
      face: MeFace.person(name),
      title: name,
      strong: unread > 0,
      corner: unread > 0 ? Badge.count(key: ValueKey('account-conversation-unread-$id'), count: unread) : null,
      lines: [if (widget.host.isNotEmpty) Text(context.l10n.messengerOnServer(widget.host))],
      onTap: recipient == null ? null : () => widget.onOpen(recipient, name, id),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cursor = _pages.lastOrNull;
    final provider = accountConversationsProvider(
      source: widget.source,
      beforeAt: cursor?.at,
      beforeId: cursor?.id,
    );
    return switch (ref.watch(provider)) {
      AsyncData(value: final conversations) => Column(
        children: [
          MeColumns(children: [for (final conversation in conversations) _row(context, conversation)]),
          if (_pages.isNotEmpty || conversations.length >= 50)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  key: const ValueKey('account-messenger-sections-chevron-left'),
                  tooltip: MaterialLocalizations.of(context)
                      .previousPageTooltip,
                  onPressed: _pages.isEmpty
                      ? null
                      : () => setState(_pages.removeLast),
                  icon: const Icon(Icons.chevron_left),
                ),
                IconButton(
                  key: const ValueKey('account-messenger-sections-chevron-right'),
                  tooltip: MaterialLocalizations.of(context).nextPageTooltip,
                  onPressed: conversations.length < 50
                      ? null
                      : () => setState(
                          () => _pages.add((
                            at: conversations.last.updatedAt,
                            id: conversations.last.id,
                          )),
                        ),
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
        ],
      ),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('account-messenger-sections-portal-source-unavailable-2'),
        onRetry: () => ref.invalidate(provider),
      ),
      _ => const LoadingView(),
    };
  }
}
