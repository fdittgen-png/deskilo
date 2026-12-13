// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4843 -- on a member's billing tab: the half-days left in their allowance this month, read from the same statement
// the booking sheet reads, so the admin and the member see one figure. A member without an allowance (no share, nothing
// granted) shows no line.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../providers/money_providers.dart';

class MemberAllowanceTile extends ConsumerWidget {
  const MemberAllowanceTile({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = currentPeriod(ref.watch(clockProvider).now());
    return switch (ref.watch(memberStatementProvider(memberId, period))) {
      AsyncData(value: final s?) when s.capHalfDays > 0 => ListTile(
        key: const ValueKey('member-allowance-left'),
        leading: const Icon(Icons.event_available_outlined),
        title: Text(
          context.l10n.uxBookingAllowanceLeftOfMember(s.remainingHalfDays),
        ),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
