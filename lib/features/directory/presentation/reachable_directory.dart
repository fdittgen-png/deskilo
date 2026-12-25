// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_entry.dart';
import '../../../core/ui/me_kit/me_face.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(context.l10n.portalReachableHeading, key: const ValueKey('reachable-heading')),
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
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (directory.status != RelationshipStatus.ready)
          MeNotice(key: const ValueKey('reachable-partial'), text: l.portalDirectoryPartial),
        if (listed.isEmpty) const _Nobody(key: ValueKey('reachable-empty-personal')),
        for (final w in listed) _workspace(context, ref, w, isOpen: isOpen(w)),
        if (directory.groups.isNotEmpty)
          _Groups(
            [
              for (final g in directory.groups)
                (entry: personalGroupEntry(g), note: g.canWrite ? null : l.groupAnnounceOnly),
            ],
            onOpenGroup: onOpenGroup,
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
    final hue = MeTokens.of(context).sourceHueOf(workspace.workspaceId);
    return MeFold(
      key: ValueKey('reachable-workspace-p-${workspace.networkId}'),
      title,
      hue: hue,
      words: workspace.testSide ? EnvironmentLabel(title, isProd: false) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (page?.status == RelationshipStatus.unavailable)
            MeNotice(
              key: ValueKey('reachable-unverified-${workspace.networkId}'),
              text: l.portalDirectoryUnverified,
            ),
          MeColumns(
            children: [
              for (final person in people)
                _Person(
                  entryKey: ValueKey('reachable-person-p-${workspace.networkId}-${person.id}'),
                  name: person.name ?? l.portalPersonHidden,
                  hue: hue,
                  onOpen: (name) => onOpen(person.id, name),
                ),
            ],
          ),
          if (page?.hasMore ?? false)
            Center(
              child: TextButton(
                key: ValueKey('reachable-more-${workspace.networkId}'),
                onPressed: () => ref.read(personalDirectoryControllerProvider.notifier).more(workspace.networkId),
                child: Text(l.portalDirectoryShowMore),
              ),
            ),
          if (isOpen)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: MeSpace.s4),
              child: PeopleWithoutAccountLine(),
            ),
        ],
      ),
    );
  }
}

/// One person the reader can write to, in the colour of the business they share.
class _Person extends StatelessWidget {
  const _Person({required this.entryKey, required this.name, required this.hue, required this.onOpen});

  /// Names the entry a tap falls on, by where the person is known from and who they are.
  final Key entryKey;
  final String name;
  final Color hue;
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) =>
      MeEntry(key: entryKey, title: name, hue: hue, face: MeFace.person(name), onTap: () => onOpen(name));
}

/// The groups the reader is in; a tap opens the group's thread. A [note] says who may write there.
class _Groups extends ConsumerWidget {
  const _Groups(this.groups, {required this.onOpenGroup});

  final List<({InboxEntry entry, String? note})> groups;
  final ValueChanged<InboxEntry>? onOpenGroup;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    void open(InboxEntry group) => switch (onOpenGroup) {
      final open? => open(group),
      null => unawaited(openInboxEntry(context, ref, group)),
    };
    return MeFold(
      key: const ValueKey('reachable-groups-heading'),
      l.portalDirectoryCount(l.portalGroupsHeading, groups.length),
      child: MeColumns(
        children: [
          for (final (:entry, :note) in groups)
            MeEntry(
              key: ValueKey('reachable-group-${entry.contextId}'),
              title: entry.title,
              face: const MeFace.group(),
              lines: [if (note != null) Text(note)],
              onTap: () => open(entry),
            ),
        ],
      ),
    );
  }
}

/// That nobody can be written to yet, and how to find somebody.
class _Nobody extends StatelessWidget {
  const _Nobody({super.key});

  @override
  Widget build(BuildContext context) =>
      MeNothing(icon: Icons.person_search_outlined, text: context.l10n.portalReachableEmpty);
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
    final byWorkspace = <String, List<ReachablePerson>>{};
    for (final r in rows) {
      if (r.id == self) continue;
      byWorkspace.putIfAbsent(r.workspaceId, () => []).add(r);
    }
    if (byWorkspace.isEmpty) return _Nobody(key: ValueKey('reachable-empty-$source'));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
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
    final name = people.first.workspaceName, hue = MeTokens.of(context).sourceHueOf(workspaceId);
    return MeFold(
      key: ValueKey('reachable-workspace-$source-$workspaceId'),
      context.l10n.portalDirectoryCount(host.isEmpty ? name : '$name · $host', people.length),
      hue: hue,
      child: MeColumns(
        children: [
          for (final person in people)
            _Person(
              entryKey: ValueKey('reachable-person-$source-$workspaceId-${person.id}'),
              name: person.name,
              hue: hue,
              onOpen: (name) => onOpen(person.id, name),
            ),
        ],
      ),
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
    final entries = ref.watch(messengerInboxProvider).value?.entries ?? const [];
    final groups = [
      for (final entry in entries)
        if (entry.kind == MessageContextKind.accountGroup) (entry: entry, note: null),
    ];
    return groups.isEmpty ? const SizedBox.shrink() : _Groups(groups, onOpenGroup: onOpenGroup);
  }
}
