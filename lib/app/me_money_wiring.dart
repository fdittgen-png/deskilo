// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What Me asks of the money feature about one business, answered from my personal home's own finance reads and grants.
// Composed here, where both features are known.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/failure/app_failure.dart';
import '../features/me/providers/me_money_ports.dart';
import '../features/money/providers/account_activity_providers.dart';
import '../features/money/providers/billing_customer_providers.dart';

/// Puts the two answers in a scope's overrides (main.dart, the demo container).
final List<Override> meMoneyFromApp = [
  openInvoicesAtProvider.overrideWith((ref) {
    final activity = ref.watch(accountActivityRepositoryProvider);
    return (workspaceId) async {
      final overview = await activity.overview();
      // mine as a member and those I read for a customer: one invoice may stand in both
      return {
        for (final i in [...overview.invoices, ...overview.billed])
          if (i.workspaceId == workspaceId && i.state.owed && !i.isCreditNote) i.id,
      }.length;
    };
  }),
  endBillingAccessProvider.overrideWith((ref) {
    final grants = ref.watch(personalBillingAccessCommandProvider);
    return (grantId) async => await grants.revoke(grantId) is CommandDone;
  }),
];
