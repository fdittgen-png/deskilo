// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2582 C2 — the allocation rules, edited from the cost allocation card: a
// rule spreads the operating costs of one purchase category over levels and
// offices by whole weights. Saving appends a revision (0531); retiring is a
// revision too, so a past month keeps the rule it was spread by. Only
// manageBilling may edit; the server checks it again.
//
// #4551 — the category is picked from the business's expense categories
// (allocationCategoriesProvider, wired by the composition root), by the text a
// purchase filed under it holds, never typed: the rule matches the purchases
// by that text.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/open_modal.dart';
import '../../application/save_allocation_rule.dart';
import '../../domain/cost_allocation_rules.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/allocation_categories_provider.dart';
import '../../providers/cost_allocation_providers.dart';
import '../../providers/workspace_providers.dart';
import 'cost_allocation_rule_form.dart';

/// The card's way into the rules, for who may change them.
class CostAllocationRulesButton extends ConsumerWidget {
  const CostAllocationRulesButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final may = ref
        .watch(myPermissionsProvider)
        .contains(WorkspacePermission.manageBilling);
    if (!may) return const SizedBox.shrink();
    return TextButton.icon(
      key: const ValueKey('allocation-rules'),
      icon: const Icon(Icons.tune),
      label: Text(context.l10n.allocationRulesButton),
      onPressed: () => showAppDialog<void>(
        context: context,
        builder: (_) => const CostAllocationRulesDialog(),
      ),
    );
  }
}

/// The rules, newest revision of each, with what they spread.
class CostAllocationRulesDialog extends ConsumerWidget {
  const CostAllocationRulesDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null) return const SizedBox.shrink();
    final rules = ref.watch(allocationRulesProvider(workspace.id));
    final categories =
        ref.watch(allocationCategoriesProvider(workspace.id)).value ??
        const <AllocationCategory>[];
    // Retiring is one question, a dialog; a revision is a form, a task.
    Future<void> edit(AllocationRule? rule, {bool retire = false}) => retire
        ? showAppDialog<void>(
            context: context,
            builder: (_) => _RetireDialog(workspaceId: workspace.id, rule: rule!),
          )
        : showTask<void>(
            context,
            size: TaskSize.standard,
            builder: (_) => CostAllocationRuleForm(workspaceId: workspace.id, rule: rule),
          );
    return AlertDialog(
      title: Text(l10n.allocationRulesTitle),
      content: SizedBox(
        width: 480,
        child: switch (rules) {
          AsyncData(:final value) when latestRevisions(value).isEmpty => Text(
            l10n.allocationRulesEmpty,
            key: const ValueKey('allocation-rules-empty'),
          ),
          AsyncData(:final value) => ListView(
            shrinkWrap: true,
            children: [
              for (final rule in latestRevisions(value))
                ListTile(
                  key: ValueKey('allocation-rule-${rule.ruleId}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    rule.category.isEmpty
                        ? l10n.allocationRuleOneLine
                        : allocationCategoryName(
                            l10n,
                            categories,
                            rule.category,
                          ),
                  ),
                  subtitle: Text(
                    [
                      l10n.allocationRuleSummary(
                        rule.basis,
                        appFormatOf(context).dates(DateShape.numeric).format(rule.effectiveFrom),
                        '${rule.revision}',
                      ),
                      if (rule.retired) l10n.allocationRuleRetired,
                    ].join(' · '),
                  ),
                  trailing: rule.retired
                      ? null
                      : Wrap(
                          children: [
                            IconButton(
                              key: ValueKey('allocation-edit-${rule.ruleId}'),
                              tooltip: l10n.allocationRuleEdit,
                              icon: const Icon(Icons.edit_outlined),
                              onPressed: () => edit(rule),
                            ),
                            IconButton(
                              key: ValueKey('allocation-retire-${rule.ruleId}'),
                              tooltip: l10n.allocationRuleRetire,
                              icon: const Icon(Icons.block),
                              onPressed: () => edit(rule, retire: true),
                            ),
                          ],
                        ),
                ),
            ],
          ),
          AsyncError(:final error) => ReadFailureBanner(
            error: error,
            onRetry: () => ref.invalidate(allocationRulesProvider(workspace.id)),
          ),
          _ => const LinearProgressIndicator(),
        },
      ),
      actions: [
        TextButton(
          key: const ValueKey('allocation-new'),
          onPressed: () => edit(null),
          child: Text(l10n.allocationRuleNew),
        ),
        TextButton(
          key: const ValueKey('allocation-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}

class _RetireDialog extends ConsumerWidget {
  const _RetireDialog({required this.workspaceId, required this.rule});

  final String workspaceId;
  final AllocationRule rule;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watched, so the command lives until the save it runs has finished.
    final save = ref.watch(saveAllocationRuleProvider);
    final l10n = context.l10n;
    final material = MaterialLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.allocationRuleRetire),
      content: Text(l10n.allocationRuleRetireBody),
      actions: [
        TextButton(
          key: const ValueKey('allocation-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(material.cancelButtonLabel),
        ),
        FilledButton(
          key: const ValueKey('allocation-retire-confirm'),
          onPressed: () async {
            final today = ref.read(clockProvider).now();
            final saved = await allocationRuleSaved(
              context,
              () => save(
                workspaceId,
                rule,
                AllocationRuleDraft(
                  category: rule.category,
                  purchaseLineId: rule.purchaseLineId,
                  effectiveFrom: DateTime(today.year, today.month),
                  basis: rule.basis,
                  weights: const [],
                  retired: true,
                ),
              ),
            );
            if (saved && context.mounted) Navigator.of(context).pop();
          },
          child: Text(l10n.allocationRuleRetire),
        ),
      ],
    );
  }
}
