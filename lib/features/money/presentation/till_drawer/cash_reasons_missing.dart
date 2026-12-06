// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4629 -- a drawer sheet that asks for a reason of a kind the business keeps none of, active: it says so, and leads whoever
// keeps the reasons to their page; anyone else reads who adds them. Never an empty choice.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../providers/till_drawer_providers.dart' show cashReasonsEditableProvider;

/// Where the reason chips stand when there is no reason to choose.
class CashReasonsMissing extends ConsumerWidget {
  const CashReasonsMissing({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final keeps = ref.watch(cashReasonsEditableProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.tillDrawerReasonsNone),
        if (keeps)
          TextButton(
            key: const ValueKey('drawer-reasons-open'),
            onPressed: () => context.push(Routes.tillCashReasons),
            child: Text(l10n.cashReasonsTitle),
          )
        else
          Text(l10n.tillDrawerReasonsAsk, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }
}
