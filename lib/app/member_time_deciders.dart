// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who can decide the time the reader records, for its form: the rule of the business over its members, without the reader.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings/active_settings.dart';
import '../core/state/settled_value.dart';
import '../features/events/domain/rule_reach.dart';
import '../features/events/domain/validation_policy.dart';
import '../features/events/domain/workspace_event.dart';
import '../features/events/providers/event_providers.dart';
import '../features/projects/providers/member_time_providers.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The deciders [memberTimeDecidersProvider] names: nobody is named while the time of members counts at once, nor before
/// the rule, the members and their names are read.
MemberTimeDeciders? _decidersOf(Ref ref) {
  if (ref.watch(activeSettingsProvider)?.read<bool>('project.member_time_review') != true) return null;
  final rules = ref.watch(validationPoliciesProvider).settled, members = ref.watch(workspaceMembersProvider).settled;
  final names = ref.watch(memberNamesProvider).settled, me = ref.watch(myMemberProvider).settled?.id;
  if (rules == null || members == null || names == null || me == null) return null;
  final rule = policyFor(EventType.projectTime.dbName, rules);
  final people = [
    for (final m in members)
      if (m.status == MemberStatus.active && !m.isManaged)
        (id: m.id, isOwner: m.isOwner, isAdmin: m.isAdmin, asks: !m.isKiosk),
  ];
  if (decidesOwnAlone(rule, people, me)) return (alone: true, who: const [], more: 0);
  final others = [for (final id in whoDecides(rule, people)) if (id != me) id];
  final known = [for (final id in others) ?names[id]].where((n) => n.trim().isNotEmpty).take(5).toList();
  return (alone: false, who: known, more: others.length - known.length);
}

/// Fills [memberTimeDecidersProvider] in for the whole app.
final memberTimeDecidersFromApp = memberTimeDecidersProvider.overrideWith(_decidersOf);
