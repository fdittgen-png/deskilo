// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What spreads the rent of a lease, said in one line on the lease. For whoever may change rules the line opens the rule, or
// the list of rules where none, two or several speak for the rent.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/cost_allocation_rules.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/cost_allocation_providers.dart';
import '../../providers/workspace_providers.dart';
import 'cost_allocation_editor.dart';
import 'cost_allocation_rule_form.dart';

/// The line of the lease [leaseId]: which rule spreads its rent, or where the rent stands without one.
class LeaseRentSpreadLine extends ConsumerWidget {
  const LeaseRentSpreadLine({super.key, required this.workspaceId, required this.leaseId});

  final String workspaceId;
  final String leaseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = leaseRentSpreadProvider(workspaceId, leaseId);
    final mayChange = ref.watch(myPermissionsProvider).contains(WorkspacePermission.manageBilling);
    return AsyncReadBody<LeaseRentSpread>.part(
      value: ref.watch(provider),
      onRetry: () => ref.invalidate(provider),
      data: (spread) {
        final open = mayChange ? _opens(context, ref, spread) : null;
        return ListTile(
          key: ValueKey('lease-rent-spread-$leaseId'),
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.leaseRentSpreadTitle),
          subtitle: Text(_said(l10n, spread)),
          trailing: open == null ? null : const Icon(Icons.tune),
          onTap: open,
        );
      },
    );
  }

  /// The state in plain words.
  String _said(AppLocalizations l10n, LeaseRentSpread spread) => switch (spread.state) {
    RentSpreadState.noBill => l10n.leaseRentSpreadNoBill,
    RentSpreadState.rule => l10n.leaseRentSpreadRule(spread.basis),
    RentSpreadState.placed => l10n.leaseRentSpreadPlaced,
    RentSpreadState.site => l10n.leaseRentSpreadSite,
    RentSpreadState.conflict => l10n.leaseRentSpreadConflict,
    RentSpreadState.none => l10n.leaseRentSpreadNone,
    RentSpreadState.mixed => l10n.leaseRentSpreadMixed,
    RentSpreadState.unknown => l10n.leaseRentSpreadUnknown,
  };

  /// What the line opens; null where no rule has a say yet or the bill itself names the place.
  VoidCallback? _opens(BuildContext context, WidgetRef ref, LeaseRentSpread spread) => switch (spread.state) {
    RentSpreadState.rule => () => _openRule(context, ref, spread.ruleId),
    RentSpreadState.none || RentSpreadState.conflict || RentSpreadState.mixed => () => _openRules(context),
    _ => null,
  };

  Future<void> _openRules(BuildContext context) =>
      showAppDialog<void>(context: context, builder: (_) => const CostAllocationRulesDialog());

  /// Opens the newest revision of the rule [ruleId] in its form, or the list when it is retired since the bill.
  Future<void> _openRule(BuildContext context, WidgetRef ref, String? ruleId) async {
    final List<AllocationRule> rules;
    try {
      rules = await ref.read(allocationRulesProvider(workspaceId).future);
    } on Object catch (e, st) {
      TraceLogger.instance.error('workspace', 'read the rule of a rent failed', error: e, stackTrace: st);
      if (context.mounted) AppSnack.error(context, context.l10n.leaseRentSpreadRuleUnread);
      return;
    }
    if (!context.mounted) return;
    final rule = latestRevisions(rules).where((r) => r.ruleId == ruleId && !r.retired).firstOrNull;
    if (rule == null) return _openRules(context);
    await showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) => CostAllocationRuleForm(workspaceId: workspaceId, rule: rule),
    );
  }
}
