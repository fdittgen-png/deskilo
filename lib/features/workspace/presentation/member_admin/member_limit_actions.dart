// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — a member's booking caps: how many open reservations they may hold
// (0044), and how many may overlap (#628, 0119). Presets, a custom count or a
// reset; the server refuses self-setting.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/member.dart';
import '../../providers/member_admin_providers.dart';
import '../../providers/workspace_providers.dart';
import 'member_command.dart';
import 'member_limit_rules.dart';

/// Caps [member]'s simultaneous open reservations (0044). Presets plus
/// a custom count and a no-limit reset; the server refuses self-setting
/// (the UI hides the button on the own row anyway).
Future<void> pickMemberReservationLimit(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final l10n = context.l10n;
  final custom = TextEditingController();
  final chosen = await showAppDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: Text(l10n.memberReservationLimitLabel),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.memberReservationLimitExplainer,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                key: const ValueKey(
                  'member-admin-actions-reservation-limit-none',
                ),
                label: Text(l10n.memberReservationLimitNone),
                selected: member.maxActiveReservations == null,
                onSelected: (_) => Navigator.of(context).pop(limitReset),
              ),
              for (final preset in reservationLimitPresets)
                ChoiceChip(
                  key: ValueKey('member-admin-actions-choice-chip-$preset'),
                  label: Text(preset.toString()),
                  selected: member.maxActiveReservations == preset,
                  onSelected: (_) => Navigator.of(context).pop(preset),
                ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          TextField(
            controller: custom,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: l10n.memberReservationLimitCustom,
              suffixIcon: HelpDot(
                l10n.helpHintMembersTopic,
                anchor: HelpAnchor.membersReservationLimit,
              ),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('member-admin-actions-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('member-admin-actions-save'),
          onPressed: () {
            final value = customLimitOf(custom.text);
            if (value != null) Navigator.of(context).pop(value);
          },
          child: Text(l10n.commonSave),
        ),
      ],
    ),
  );
  if (chosen == null || !context.mounted) return;
  final limit = limitOfPick(chosen);
  if (limit == member.maxActiveReservations) return;

  if (!await runMemberCommand(
    context,
    message: 'reservation limit update failed',
    action: () => ref
        .read(memberAdminCommandsProvider)
        .setReservationLimit(member, limit),
  )) {
    return;
  }
  ref.invalidate(workspaceMembersProvider);
}

/// #628 (migration 0119) — how many OVERLAPPING bookings [member] may
/// hold. Presets plus a workspace-default reset; the server refuses
/// self-setting exactly like the 0044 cap above.
Future<void> pickMemberSimultaneousLimit(
  BuildContext context,
  WidgetRef ref,
  Member member,
) async {
  final l10n = context.l10n;
  final chosen = await showAppDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      scrollable: true,
      title: HelpDotTitle(
        l10n.memberSimultaneousLimitLabel,
        l10n.helpHintMembersTopic,
        anchor: HelpAnchor.membersSimultaneous,
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.memberSimultaneousLimitExplainer,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: AppSpacing.md),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                key: const Key('simultaneous-default'),
                label: Text(l10n.memberSimultaneousLimitDefault),
                selected: member.maxSimultaneousReservations == null,
                onSelected: (_) => Navigator.of(context).pop(limitReset),
              ),
              for (final preset in simultaneousLimitPresets)
                ChoiceChip(
                  key: Key('simultaneous-$preset'),
                  label: Text(preset.toString()),
                  selected: member.maxSimultaneousReservations == preset,
                  onSelected: (_) => Navigator.of(context).pop(preset),
                ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('member-admin-actions-cancel-2'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
      ],
    ),
  );
  if (chosen == null || !context.mounted) return;
  final limit = limitOfPick(chosen);
  if (limit == member.maxSimultaneousReservations) return;

  if (!await runMemberCommand(
    context,
    message: 'simultaneous limit update failed',
    action: () => ref
        .read(memberAdminCommandsProvider)
        .setSimultaneousLimit(member, limit),
  )) {
    return;
  }
  ref.invalidate(workspaceMembersProvider);
}
