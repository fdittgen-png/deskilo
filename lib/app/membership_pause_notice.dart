// SPDX-License-Identifier: AGPL-3.0-or-later
//
// In the member's own finances: that the membership is paused, from when and until when, as it decides what is charged.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/i18n/format_controller.dart';
import '../core/l10n/context_l10n.dart';
import '../core/state/settled_value.dart';
import '../core/time/clock.dart';
import '../core/ui/inline_banner.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/member_term_change.dart';
import '../features/workspace/providers/member_term_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// The days of the pause of [memberId] that holds on [today] or is the next to come, among [changes]; null without one. Its
/// end is null while the membership is paused until it is resumed.
@visibleForTesting
({DateTime from, DateTime? until})? membershipPauseOf(String memberId, List<MemberTermChange> changes, DateTime today) {
  final status = [
    for (final c in changes)
      if (c.memberId == memberId &&
          c.kind == MemberTermKind.status &&
          (c.state == MemberTermState.applied || c.state == MemberTermState.scheduled))
        c,
  ]..sort((a, b) => a.dueOn.compareTo(b.dueOn));
  for (final (i, c) in status.indexed) {
    if (c.toStatus != MemberStatus.paused.name) continue;
    // the next change of the status ends it, whoever made it
    final end = status.skip(i + 1).where((n) => n.toStatus != MemberStatus.paused.name).firstOrNull?.dueOn;
    if (end == null || end.isAfter(today)) return (from: c.dueOn, until: end);
  }
  return null;
}

/// The notice of the reader's own pause; nothing for somebody else's account and where no pause holds or is planned.
class MembershipPauseNotice extends ConsumerWidget {
  const MembershipPauseNotice({super.key, required this.memberId});

  /// Whose finances the page shows.
  final String? memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(myMemberProvider).settled;
    if (me == null || me.id != memberId) return const SizedBox.shrink();
    final l10n = context.l10n;
    final today = ref.watch(businessDateOfProvider)(ref.watch(clockProvider).now());
    final changes = ref.watch(memberTermChangesProvider).settled;
    final pause = changes == null ? null : membershipPauseOf(me.id, changes, today);
    final day = appFormatOf(context).date;
    final text = switch (pause) {
      (:final from, :final until?) => l10n.myMembershipPaused(day(from), day(until)),
      (:final from, until: null) => l10n.myMembershipPausedOpen(day(from)),
      null => me.status == MemberStatus.paused && changes != null ? l10n.memberPlanPausedNoDates : null,
    };
    if (text == null) return const SizedBox.shrink();
    return InlineBanner(key: const ValueKey('membership-pause'), icon: Icons.pause_circle_outline, text: text);
  }
}
