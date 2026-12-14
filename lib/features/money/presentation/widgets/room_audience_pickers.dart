// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/roles/audience_roles.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../providers/room_rental_providers.dart';

/// #2575 -- who else a rented room is open to: roles and plans as chips,
/// members picked from the space's own and shown as removable chips. The
/// sets are the caller's; [onEdited] is called after each edit of them.
class RoomAudiencePickers extends ConsumerWidget {
  const RoomAudiencePickers({
    super.key,
    required this.workspaceId,
    required this.roleIds,
    required this.planIds,
    required this.memberIds,
    required this.onEdited,
  });

  final String workspaceId;
  final Set<String> roleIds;
  final Set<String> planIds;
  final Set<String> memberIds;
  final VoidCallback onEdited;

  void _toggle(Set<String> ids, String id, {required bool on}) {
    if (on) {
      ids.add(id);
    } else {
      ids.remove(id);
    }
    onEdited();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final label = Theme.of(context).textTheme.labelLarge;
    final language = Localizations.localeOf(context).languageCode;
    final roles = ref.watch(audienceRolesProvider);
    final plansRead = ref.watch(roomPlansProvider(workspaceId));
    // #3680 — the choices are offered only from a list that was read.
    final standIn = ReadsAnswer.of([plansRead]).standIn(
      onRetry: () => ref.invalidate(roomPlansProvider(workspaceId)),
    );
    if (standIn != null) return standIn;
    // #4042 — plans are retired: a room offers none to add; the plans it
    // names already are shown so they can be taken away.
    final plans = [
      for (final p in plansRead.requireValue)
        if (planIds.contains(p.id)) p,
    ];
    final members = ref.watch(audienceMembersProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (roles.isNotEmpty) ...[
          Text(l10n.roomRentFieldRoles, style: label),
          AppFilterChips<String>(
            choices: [
              for (final role in roles)
                AppChoice(value: role.id, label: role.nameIn(language), key: ValueKey('room-rent-role-${role.id}')),
            ],
            selected: roleIds,
            onToggled: (id) => _toggle(roleIds, id, on: !roleIds.contains(id)),
          ),
        ],
        if (plans.isNotEmpty) ...[
          Text(l10n.roomRentFieldPlans, style: label),
          AppFilterChips<String>(
            choices: [
              for (final plan in plans)
                AppChoice(value: plan.id, label: plan.name, key: ValueKey('room-rent-plan-${plan.id}')),
            ],
            selected: planIds,
            onToggled: (id) => _toggle(planIds, id, on: !planIds.contains(id)),
          ),
        ],
        if (members.isNotEmpty) ...[
          Text(l10n.roomRentFieldMembers, style: label),
          Wrap(
            spacing: AppSpacing.sm,
            children: [
              for (final id in memberIds)
                InputChip(
                  key: ValueKey('room-rent-member-$id'),
                  label: Text(members[id] ?? id),
                  onDeleted: () {
                    TaskSession.maybeOf(context)?.markChanged();
                    _toggle(memberIds, id, on: false);
                  },
                ),
            ],
          ),
          // Re-created after each pick, so the field is ready again.
          KeyedSubtree(
            key: ValueKey(memberIds.length),
            child: AppDropdownField<String>(
              key: const ValueKey('room-rent-member-add'),
              label: l10n.roomRentAddMember,
              items: [
                for (final e in members.entries)
                  if (!memberIds.contains(e.key)) (e.key, e.value),
              ],
              onChanged: (v) {
                if (v == null) return;
                TaskSession.maybeOf(context)?.markChanged();
                _toggle(memberIds, v, on: true);
              },
            ),
          ),
        ],
      ],
    );
  }
}
