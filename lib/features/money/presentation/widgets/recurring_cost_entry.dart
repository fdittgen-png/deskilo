// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The way to the recurring costs from the purchases: the button, or, while the function is off, the line that tells an
// owner what to switch on.
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';

/// The entry of the recurring costs among the purchases for a person who may [manage] them. [on]: the function is
/// switched on. While it is off only an [owner] sees anything, because only an owner can change that.
List<Widget> recurringCostEntry({required bool manage, required bool on, required bool owner}) => [
  if (manage && on) const _RecurringCostsButton() else if (owner && !on) const _SwitchOnLine(),
];

/// The button that opens the page.
class _RecurringCostsButton extends StatelessWidget {
  const _RecurringCostsButton();

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const ValueKey('recurring-costs-button'),
    onPressed: () => context.push(Routes.moneyRecurringCosts),
    icon: const Icon(Icons.event_repeat_outlined),
    label: Text(context.l10n.recurringCostsTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
  );
}

/// What to switch on, one line that leads to the functions.
class _SwitchOnLine extends StatelessWidget {
  const _SwitchOnLine();

  @override
  Widget build(BuildContext context) => TextButton(
    key: const ValueKey('recurring-costs-off'),
    onPressed: () => context.push(Routes.features),
    child: Text(context.l10n.recurringCostsOff(context.l10n.scheduledExpensesTitle)),
  );
}
