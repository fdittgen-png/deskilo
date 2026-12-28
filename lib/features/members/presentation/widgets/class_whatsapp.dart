// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups of a class, a course or an activity on the page of it, and the way to send word of it to a group.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../domain/whatsapp_group.dart';
import '../../providers/whatsapp_group_providers.dart';
import 'my_whatsapp_groups.dart';
import 'whatsapp_send_sheet.dart';

/// What a group can be of, the nearest first: the course, the class, its activity.
typedef WhatsappSubjects = List<({WhatsappAudienceKind kind, String id})>;

/// The groups of [subjects] meant for the person and, with [texts], the button that sends one of those to a group they are given;
/// nothing where they are given no group.
class ClassWhatsapp extends ConsumerWidget {
  const ClassWhatsapp({super.key, required this.workspaceId, required this.subjects, required this.texts, required this.link});

  final String workspaceId;
  final WhatsappSubjects subjects;

  /// What can be said of the class, the one that is true now first; none for whoever may not send word of it.
  final List<WhatsappSendingText> texts;

  /// The page of the class in DesKilo.
  final String link;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final read = ref.watch(myWhatsappGroupsProvider(workspaceId));
    if (read case AsyncError(:final error) when !read.hasValue) {
      return ReadFailureBanner(
        error: error,
        retryKey: const ValueKey('class-whatsapp-again'),
        onRetry: () => ref.invalidate(myWhatsappGroupsProvider(workspaceId)),
      );
    }
    // a failed read was told above; while the first one is on its way nothing stands here
    final groups = read.value;
    if (groups == null || groups.isEmpty) return const SizedBox.shrink();
    final own = _groupsOf(groups, subjects);
    // the group of the class first, then the one for everybody, then the others
    bool forAll(MyWhatsappGroup group) => group.openToEverybody;
    final offered = <MyWhatsappGroup>{...own, ...groups.where(forAll), ...groups};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (own.isNotEmpty) const WhatsappGroupsHeading(),
        for (final group in own) WhatsappGroupLine(workspaceId: workspaceId, group: group, alone: false),
        if (texts.isNotEmpty) TextButton.icon(
          key: const ValueKey('class-whatsapp-send'),
          icon: const Icon(Icons.open_in_new, size: 18),
          label: Text(context.l10n.whatsappSendWord),
          onPressed: () => showWhatsappSendSheet(context, (
            workspaceId: workspaceId,
            groups: [for (final group in offered) (id: group.id, name: group.name)],
            about: texts.first.about,
            link: link,
          ), texts: texts),
        ),
      ],
    );
  }
}

/// Those of [groups] that are for one of [subjects], in the order of those.
List<MyWhatsappGroup> _groupsOf(List<MyWhatsappGroup> groups, WhatsappSubjects subjects) => [
  for (final (:kind, :id) in subjects)
    for (final group in groups)
      if (group.audience case final audience? when audience.kind == kind && audience.id == id) group,
];
