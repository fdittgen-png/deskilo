// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/initials.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/presentation/widgets/people_without_account.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/messenger.dart';
import '../domain/personal_message_directory.dart';
import '../domain/public_workspace.dart';
import '../domain/recipient_search.dart';
import '../providers/directory_providers.dart';
import '../providers/messenger_providers.dart';
import '../providers/personal_directory_providers.dart';
import 'messenger/environment_pill.dart';
import 'messenger/open_inbox_entry.dart';

/// A new discussion starts from who I can write to: the people of each
/// workspace I share, one collapsible section per workspace with its
/// count, then the groups I am in. A person in two workspaces is listed
/// under both. The server already applied reachability, blocks and each
/// space's directory switch, so nothing here decides who may be written
/// to; finding someone by name is the typeahead's job
/// (messenger/recipient_typeahead.dart).
///
/// #2472 (P) — the directory is read at my personal home
/// (my_personal_message_directory_v1): my workspaces from verified
/// membership facts and local memberships, their people paged, my groups.
/// Only a home without that reader keeps the per-server directory
/// (my_reachable_people on each server).
class ReachableSection extends ConsumerWidget {
  const ReachableSection({
    super.key,
    required this.servers,
    required this.onOpen,
    this.self,
    this.onOpenGroup,
  });

  /// Server origin to its host label; '' is this server.
  final Map<String, String> servers;

  /// Opens a group somewhere else than its own page (the messenger's pane).
  final ValueChanged<InboxEntry>? onOpenGroup;

  /// My own account on this server, never listed.
  final String? self;
  final void Function(String source, String id, String name) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final directory = ref.watch(personalDirectoryControllerProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.md),
          child: Text(
            context.l10n.portalReachableHeading,
            key: const ValueKey('reachable-heading'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        ...switch (directory) {
          AsyncData(:final value) => [
            _PersonalDirectorySections(
              directory: value,
              onOpen: (id, name) => onOpen('', id, name),
              onOpenGroup: onOpenGroup,
            ),
          ],
          // #4414 kept: a server without the directory is not a failed read
          AsyncError(:final error) when personalDirectoryUnsupported(error) =>
            [
              for (final server in servers.entries)
                _ReachableDirectory(
                  key: ValueKey('reachable-${server.key}'),
                  source: server.key,
                  host: server.value,
                  self: server.key.isEmpty ? self : null,
                  onOpen: (id, name) => onOpen(server.key, id, name),
                ),
              _ReachableGroups(onOpenGroup: onOpenGroup),
            ],
          AsyncError(:final error) => [
            ReadFailureBanner(
              error: error,
              retryKey: const ValueKey('reachable-retry-personal'),
              onRetry: () => ref.invalidate(personalDirectoryControllerProvider),
            ),
          ],
          _ => [const LoadingView()],
        },
      ],
    );
  }
}

/// The personal home's directory: a section per workspace with the people
/// loaded so far and Show more while there are others, then my groups.
class _PersonalDirectorySections extends ConsumerWidget {
  const _PersonalDirectorySections({
    required this.directory,
    required this.onOpen,
    required this.onOpenGroup,
  });

  final PersonalDirectory directory;
  final void Function(String id, String name) onOpen;
  final ValueChanged<InboxEntry>? onOpenGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final open = ref.watch(currentWorkspaceProvider).value;
    final withoutAccount = ref.watch(peopleToInviteProvider).isNotEmpty;
    bool isOpen(DirectoryWorkspace w) =>
        open != null && w.networkId == (open.networkId.isEmpty ? open.id : open.networkId);
    final listed = directory.workspaces.where(
      (w) =>
          // nobody to write to is no reason to keep back that somebody gets no messages
          (withoutAccount && isOpen(w)) ||
          (directory.people[w.networkId]?.items.isNotEmpty ?? false) ||
          directory.people[w.networkId]?.status ==
              RelationshipStatus.unavailable,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (directory.status != RelationshipStatus.ready)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              l.portalDirectoryPartial,
              key: const ValueKey('reachable-partial'),
            ),
          ),
        if (listed.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              l.portalReachableEmpty,
              key: const ValueKey('reachable-empty-personal'),
            ),
          ),
        for (final w in listed) _workspace(context, ref, w, isOpen: isOpen(w)),
        if (directory.groups.isNotEmpty)
          ExpansionTile(
            key: const ValueKey('reachable-groups-heading'),
            initiallyExpanded: true,
            tilePadding: EdgeInsets.zero,
            title: Text(
              l.portalDirectoryCount(
                l.portalGroupsHeading,
                directory.groups.length,
              ),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            children: [
              for (final g in directory.groups)
                ListTile(
                  key: ValueKey('reachable-group-${g.id}'),
                  leading: RecipientAvatar(name: g.title, group: true),
                  title: Text(g.title),
                  subtitle: g.canWrite ? null : Text(l.groupAnnounceOnly),
                  onTap: () => onOpenGroup != null
                      ? onOpenGroup!(personalGroupEntry(g))
                      : unawaited(
                          openInboxEntry(context, ref, personalGroupEntry(g)),
                        ),
                ),
            ],
          ),
      ],
    );
  }

  /// One business with its people; of the open one ([isOpen]) also how many have no account.
  Widget _workspace(
    BuildContext context,
    WidgetRef ref,
    DirectoryWorkspace workspace, {
    required bool isOpen,
  }) {
    final l = context.l10n;
    final page = directory.people[workspace.networkId];
    final people = page?.items ?? const <DirectoryPerson>[];
    final title = l.portalDirectoryCount(workspace.name ?? l.meRefUnnamed, people.length);
    final style = Theme.of(context).textTheme.titleSmall;
    return ExpansionTile(
      key: ValueKey('reachable-workspace-p-${workspace.networkId}'),
      initiallyExpanded: true,
      tilePadding: EdgeInsets.zero,
      title: workspace.testSide
          ? DefaultTextStyle.merge(style: style, child: EnvironmentLabel(title, isProd: false))
          : Text(title, style: style),
      children: [
        if (page?.status == RelationshipStatus.unavailable)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
            child: Text(
              l.portalDirectoryUnverified,
              key: ValueKey('reachable-unverified-${workspace.networkId}'),
            ),
          ),
        for (final person in people)
          ListTile(
            key: ValueKey(
              'reachable-person-p-${workspace.networkId}-${person.id}',
            ),
            leading: RecipientAvatar(
              name: person.name ?? l.portalPersonHidden,
            ),
            title: Text(person.name ?? l.portalPersonHidden),
            trailing: const Icon(Icons.chat_outlined),
            onTap: () =>
                onOpen(person.id, person.name ?? l.portalPersonHidden),
          ),
        if (page?.hasMore ?? false)
          TextButton(
            key: ValueKey('reachable-more-${workspace.networkId}'),
            onPressed: () => ref
                .read(personalDirectoryControllerProvider.notifier)
                .more(workspace.networkId),
            child: Text(l.portalDirectoryShowMore),
          ),
        if (isOpen) const PeopleWithoutAccountLine(),
      ],
    );
  }
}

/// A row's avatar: the initials of [name], or a group's icon.
class RecipientAvatar extends StatelessWidget {
  const RecipientAvatar({super.key, required this.name, this.group = false});
  final String name;
  final bool group;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CircleAvatar(
      radius: 18,
      child: group
          ? const Icon(Icons.group_outlined, size: 20)
          : Text(initialsOf(name)),
    ),
  );
}

/// The people one server lists, grouped by the workspace I share with them.
class _ReachableDirectory extends ConsumerWidget {
  const _ReachableDirectory({
    super.key,
    required this.source,
    required this.host,
    required this.self,
    required this.onOpen,
  });

  final String source, host;
  final String? self;
  final void Function(String id, String name) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return switch (ref.watch(reachablePeopleProvider(source: source))) {
      AsyncData(value: final rows) => _sections(context, rows),
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        retryKey: ValueKey('reachable-retry-$source'),
        onRetry: () => ref.invalidate(reachablePeopleProvider(source: source)),
      ),
      _ => const LoadingView(),
    };
  }

  Widget _sections(BuildContext context, List<ReachablePerson> rows) {
    final l = context.l10n;
    final byWorkspace = <String, List<ReachablePerson>>{};
    for (final r in rows) {
      if (r.id == self) continue;
      byWorkspace.putIfAbsent(r.workspaceId, () => []).add(r);
    }
    if (byWorkspace.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Text(
          l.portalReachableEmpty,
          key: ValueKey('reachable-empty-$source'),
        ),
      );
    }
    return Column(
      children: [
        for (final entry in byWorkspace.entries)
          _section(context, entry.key, entry.value),
      ],
    );
  }

  Widget _section(
    BuildContext context,
    String workspaceId,
    List<ReachablePerson> people,
  ) {
    final name = people.first.workspaceName;
    return ExpansionTile(
      key: ValueKey('reachable-workspace-$source-$workspaceId'),
      initiallyExpanded: true,
      tilePadding: EdgeInsets.zero,
      title: Text(
        context.l10n.portalDirectoryCount(
          host.isEmpty ? name : '$name · $host',
          people.length,
        ),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      children: [
        for (final person in people)
          ListTile(
            key: ValueKey('reachable-person-$source-$workspaceId-${person.id}'),
            leading: RecipientAvatar(name: person.name),
            title: Text(person.name),
            trailing: const Icon(Icons.chat_outlined),
            onTap: () => onOpen(person.id, person.name),
          ),
      ],
    );
  }
}

/// The groups I am in, as the unified inbox knows them — every one, with
/// or without a message; tapping opens the group thread.
class _ReachableGroups extends ConsumerWidget {
  const _ReachableGroups({required this.onOpenGroup});

  final ValueChanged<InboxEntry>? onOpenGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final entries = ref.watch(messengerInboxProvider).value?.entries ?? const [];
    final groups = [
      for (final e in entries)
        if (e.kind == MessageContextKind.accountGroup) e,
    ];
    if (groups.isEmpty) return const SizedBox.shrink();
    return ExpansionTile(
      key: const ValueKey('reachable-groups-heading'),
      initiallyExpanded: true,
      tilePadding: EdgeInsets.zero,
      title: Text(
        l.portalDirectoryCount(l.portalGroupsHeading, groups.length),
        style: Theme.of(context).textTheme.titleSmall,
      ),
      children: [
        for (final g in groups)
          ListTile(
            key: ValueKey('reachable-group-${g.contextId}'),
            leading: RecipientAvatar(name: g.title, group: true),
            title: Text(g.title),
            onTap: () => onOpenGroup != null
                ? onOpenGroup!(g)
                : unawaited(openInboxEntry(context, ref, g)),
          ),
      ],
    );
  }
}
