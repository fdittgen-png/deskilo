// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #825 — a member's booking caps: how many open reservations they may hold
// (0044), and how many may overlap (#628, 0119). Both are picked in the one
// dialog of a cap; the server refuses self-setting.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../domain/member.dart';
import '../../providers/member_admin_providers.dart';
import '../../providers/workspace_providers.dart';
import 'member_command.dart';
import 'member_limit_picker.dart';
import 'member_limit_rules.dart';

/// Caps [member]'s simultaneous open reservations (0044): a preset, another
/// number or no limit.
Future<void> pickMemberReservationLimit(BuildContext context, WidgetRef ref, Member member) async {
  final l10n = context.l10n;
  final pick = await pickMemberLimit(
    context,
    MemberLimitChoice(
      title: l10n.memberReservationLimitLabel,
      explanation: l10n.memberReservationLimitExplainer,
      helpAnchor: HelpAnchor.membersReservationLimit,
      resetLabel: l10n.memberReservationLimitNone,
      presets: reservationLimitPresets,
      current: member.maxActiveReservations,
      resetKey: const ValueKey('member-admin-actions-reservation-limit-none'),
      presetKey: (preset) => ValueKey('member-admin-actions-choice-chip-$preset'),
      cancelKey: const ValueKey('member-admin-actions-cancel'),
      field: (
        label: l10n.memberReservationLimitCustom,
        read: customLimitOf,
        problem: l10n.billingBandToRange('${reservationLimitRange.min}', '${reservationLimitRange.max}'),
      ),
    ),
  );
  if (!context.mounted || !_changes(pick, member.maxActiveReservations)) return;
  if (!await runMemberCommand(
    context,
    message: 'reservation limit update failed',
    action: () => ref.read(memberAdminCommandsProvider).setReservationLimit(member, _limitOf(pick)),
  )) {
    return;
  }
  ref.invalidate(workspaceMembersProvider);
}

/// #628 (migration 0119) — how many OVERLAPPING bookings [member] may
/// hold: a preset or the business's default.
Future<void> pickMemberSimultaneousLimit(BuildContext context, WidgetRef ref, Member member) async {
  final l10n = context.l10n;
  final pick = await pickMemberLimit(
    context,
    MemberLimitChoice(
      title: l10n.memberSimultaneousLimitLabel,
      explanation: l10n.memberSimultaneousLimitExplainer,
      helpAnchor: HelpAnchor.membersSimultaneous,
      resetLabel: l10n.memberSimultaneousLimitDefault,
      presets: simultaneousLimitPresets,
      current: member.maxSimultaneousReservations,
      resetKey: const ValueKey('simultaneous-default'),
      presetKey: (preset) => ValueKey('simultaneous-$preset'),
      cancelKey: const ValueKey('member-admin-actions-cancel-2'),
    ),
  );
  if (!context.mounted || !_changes(pick, member.maxSimultaneousReservations)) return;
  if (!await runMemberCommand(
    context,
    message: 'simultaneous limit update failed',
    action: () => ref.read(memberAdminCommandsProvider).setSimultaneousLimit(member, _limitOf(pick)),
  )) {
    return;
  }
  ref.invalidate(workspaceMembersProvider);
}

/// The cap [pick] stores: a number, or none after a reset.
int? _limitOf(MemberLimitPick pick) => switch (pick) {
  LimitNumber(:final value) => value,
  LimitReset() || LimitCancelled() => null,
};

/// Whether [pick] asks for another cap than [current].
bool _changes(MemberLimitPick pick, int? current) => pick is! LimitCancelled && _limitOf(pick) != current;
