// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../domain/validation_policy.dart';
import '../../domain/validator_scope.dart';

/// What a rule holds that cannot be changed while the function behind it is switched off, as text: it keeps applying, so
/// whoever changes the rest of the rule reads it.
class PolicyKeptChoices extends StatelessWidget {
  /// The choices of [policy] behind the functions that are off. [names] are the persons it lists who are still here;
  /// the amount is one in [currency].
  const PolicyKeptChoices({
    super.key,
    required this.policy,
    required this.names,
    required this.currency,
    required this.scopesOn,
    required this.chainOn,
  });

  /// The rule as it is stored.
  final ValidationPolicy policy;

  /// The names of the listed persons, in the order of the business's list.
  final List<String> names;

  /// The currency of the business.
  final String currency;

  /// Whether who validates can be chosen; then the editor offers it and nothing of it is said here.
  final bool scopesOn;

  /// Whether the order, the owner's exception and the amount can be chosen.
  final bool chainOn;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scope = switch (ValidatorScope.fromWire(policy.validatorScope)) {
      ValidatorScope.listed => l10n.validationScopeListed,
      ValidatorScope.members => l10n.validationScopeMembers,
      // the administrators stay a choice of the editor; a scope this version does not know has no name to show
      ValidatorScope.admins || ValidatorScope.unknown => null,
    };
    final who = [
      if (!scopesOn && scope != null) _choice(l10n.validationScopeLabel, [scope, if (names.isNotEmpty) names.join(', ')]),
    ];
    final chain = [
      if (!chainOn) ...[
        if (policy.ownerMaySelfValidate) _choice(l10n.validationOwnerSelf, [l10n.validationOwnerSelfDesc]),
        if (policy.minAmountCents > 0)
          _choice(l10n.validationMinAmount, [appFormatOf(context).moneyIn(currency).formatMinor(policy.minAmountCents)]),
        if (policy.sequential) _choice(l10n.validationSequential, [l10n.validationSequentialDesc]),
      ],
    ];
    if (who.isEmpty && chain.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('policy-kept-choices'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ...who,
        if (who.isNotEmpty) _whyFixed(context, l10n.featureValidationScopesTitle),
        ...chain,
        if (chain.isNotEmpty) _whyFixed(context, l10n.featureValidationChainTitle),
      ],
    );
  }

  /// One stored choice: its name as the editor calls it, and [lines] under it.
  Widget _choice(String title, List<String> lines) => ListTile(
        contentPadding: EdgeInsets.zero,
        title: Text(title),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [for (final line in lines) Text(line)],
        ),
      );

  /// Why the choices above have no field: [function] is off.
  Widget _whyFixed(BuildContext context, String function) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Text(
        context.l10n.closedPageFunctionOff(function),
        style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}
