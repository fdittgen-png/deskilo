// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4844 -- at the top of Settings › My membership: the member's plan (their
// share) and this month's allowance in half-days, included, used and left.
// Read from the member's own statement, the one the booking sheet reads for
// the allowance; no amount is drawn, so it holds with the Money module off.
// No statement, or one with no plan or no allowance, shows nothing. The route hands it to
// Settings, which sits below Money in the feature layers.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/rate_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../providers/money_providers.dart';

class MyMembershipPlanTile extends ConsumerWidget {
  const MyMembershipPlanTile({super.key, required this.memberId});

  final String memberId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = currentPeriod(ref.watch(clockProvider).now());
    return switch (ref.watch(memberStatementProvider(memberId, period))) {
      AsyncData(value: final s?) when s.hasPlan && s.capHalfDays > 0 => ListTile(
        key: const ValueKey('settings-membership-plan'),
        leading: const Icon(Icons.card_membership_outlined),
        title: Text(context.l10n.myMembershipPlanShare(ratePercentText(
          s.subscriptionPct,
          locale: appFormatOf(context).locale,
        ))),
        subtitle: Text(context.l10n.myMembershipAllowance(
          s.capHalfDays,
          s.usedHalfDays,
          s.remainingHalfDays,
        )),
      ),
      _ => const SizedBox.shrink(),
    };
  }
}
