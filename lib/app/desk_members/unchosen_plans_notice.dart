// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Above the members: how many people have a plan nobody chose and what these
// plans cost a month, who they are, and the tap that takes the plans away.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/i18n/money_format.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/guarded.dart';
import '../../core/ui/adaptive/task_choice.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/async_read_body.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/workspace/domain/unchosen_plans_repository.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/member_term_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// The plans nobody chose in the open business; none for a person who may not
/// manage its members, without asking the server.
final _unchosenPlansProvider = FutureProvider.autoDispose<UnchosenPlans>((
  ref,
) async {
  final mayManage = ref
      .watch(myPermissionsProvider)
      .contains(WorkspacePermission.manageMembers);
  final repository = ref.watch(workspaceRepositoryProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (!mayManage || workspace == null) return const UnchosenPlans();
  return repository.fetchUnchosenPlans(workspace.id);
}, name: '_unchosenPlansProvider');

/// Says how many people have a plan nobody chose, while there are any.
class UnchosenPlansNotice extends ConsumerWidget {
  const UnchosenPlansNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(_unchosenPlansProvider)) {
        AsyncData(:final value) when value.people.isNotEmpty => _Notice(
          plans: value,
        ),
        AsyncError(:final error, isLoading: false) => ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(_unchosenPlansProvider),
        ),
        _ => const SizedBox.shrink(),
      };
}

/// The sentence with its two buttons.
class _Notice extends ConsumerStatefulWidget {
  const _Notice({required this.plans});

  final UnchosenPlans plans;

  @override
  ConsumerState<_Notice> createState() => _NoticeState();
}

class _NoticeState extends ConsumerState<_Notice> {
  /// While the plans are being taken away neither button answers.
  bool _busy = false;

  /// Takes the listed plans away and says how many people have none now. The
  /// list is read again either way: a refusal means it changed.
  Future<void> _clear(String workspaceId) async {
    final l10n = context.l10n;
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() => _busy = true);
    UnchosenPlansCleared? cleared;
    await runGuarded(
      context,
      domain: 'workspace',
      message: 'taking away unchosen plans failed',
      errorText: l10n.unchosenPlansNotCleared,
      action: () async => cleared = await ref
          .read(workspaceRepositoryProvider)
          .clearUnchosenPlans(workspaceId, widget.plans),
    );
    if (cleared case (:final changed, :final waiting) when mounted) {
      AppSnack.success(
        context,
        [
          if (changed > 0) l10n.unchosenPlansCleared(changed),
          if (waiting > 0) l10n.unchosenPlansWaiting(waiting),
        ].join(' '),
      );
    }
    if (mounted) setState(() => _busy = false);
    container
      ..invalidate(workspaceMembersProvider)
      ..invalidate(myMemberProvider)
      ..invalidate(memberTermChangesProvider)
      ..invalidate(memberStatementProvider)
      ..invalidate(_unchosenPlansProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final workspace = switch (ref.watch(currentWorkspaceProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    if (workspace == null) return const SizedBox.shrink();
    final money = appFormatOf(context).moneyIn(workspace.currencyCode);
    final plans = widget.plans;
    return Card(
      key: const ValueKey('unchosen-plans'),
      margin: const EdgeInsets.all(AppSpacing.md),
      color: scheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.unchosenPlansLine(
                plans.people.length,
                money.formatMinor(plans.monthlyMinor),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                TextButton(
                  key: const ValueKey('unchosen-plans-see'),
                  onPressed: _busy
                      ? null
                      : () => _showPeople(context, plans, money),
                  child: Text(l10n.unchosenPlansSee),
                ),
                FilledButton.tonal(
                  key: const ValueKey('unchosen-plans-clear'),
                  onPressed: _busy ? null : () => _clear(workspace.id),
                  child: Text(l10n.unchosenPlansClear),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Lists [plans] by name with each share and its monthly amount.
Future<void> _showPeople(
  BuildContext context,
  UnchosenPlans plans,
  MoneyFormat money,
) => showTask<void>(
  context,
  size: TaskSize.short,
  builder: (_) => UnchosenPlanPeople(plans: plans, money: money),
);

/// The people of a list of plans nobody chose.
@visibleForTesting
class UnchosenPlanPeople extends ConsumerWidget {
  const UnchosenPlanPeople({
    super.key,
    required this.plans,
    required this.money,
  });

  final UnchosenPlans plans;
  final MoneyFormat money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final names = switch (ref.watch(memberNamesProvider)) {
      AsyncData(:final value) => value,
      _ => const <String, String>{},
    };
    return TaskChoice(
      title: l10n.unchosenPlansTitle,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.unchosenPlansExplain),
          const SizedBox(height: AppSpacing.sm),
          for (final person in plans.people)
            ListTile(
              key: ValueKey('unchosen-plan-${person.memberId}'),
              contentPadding: EdgeInsets.zero,
              title: Text(names[person.memberId] ?? ''),
              subtitle: Text(
                l10n.planLevelMonth(
                  format.ratePercent(person.share),
                  money.formatMinor(person.monthlyMinor),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).closeButtonLabel),
        ),
      ],
    );
  }
}
