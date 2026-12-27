// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Above the members: the charges and payments of people without an account
// that were never booked, with the amount and the two answers per person.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/data/retry.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/trace/guarded.dart';
import '../../core/ui/app_snack.dart';
import '../../core/ui/async_read_body.dart';
import '../../features/events/domain/stuck_decisions_repository.dart';
import '../../features/events/providers/event_providers.dart';
import '../../features/money/providers/money_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';

/// What was never booked in the open business and the reader may decide; the
/// server leaves out what they may not.
final _stuckDecisionsProvider = FutureProvider.autoDispose<List<StuckDecision>>((
  ref,
) async {
  final repository = ref.watch(eventRepositoryProvider);
  final workspace = await ref.watch(currentWorkspaceProvider.future);
  if (workspace == null) return const [];
  return repository.fetchStuckDecisions(workspace.id);
}, name: '_stuckDecisionsProvider');

/// One card per person with something that was never booked.
class StuckDecisionsNotice extends ConsumerWidget {
  const StuckDecisionsNotice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      switch (ref.watch(_stuckDecisionsProvider)) {
        AsyncData(:final value) when value.isNotEmpty => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final person in value)
              _PersonCard(key: ValueKey('stuck-${person.memberId}'), stuck: person),
          ],
        ),
        AsyncError(:final error, isLoading: false) => ReadFailureBanner(
          error: error,
          onRetry: () => ref.invalidate(_stuckDecisionsProvider),
        ),
        _ => const SizedBox.shrink(),
      };
}

/// What was never booked for one person, with the two answers.
class _PersonCard extends ConsumerStatefulWidget {
  const _PersonCard({super.key, required this.stuck});

  final StuckDecision stuck;

  @override
  ConsumerState<_PersonCard> createState() => _PersonCardState();
}

class _PersonCardState extends ConsumerState<_PersonCard> {
  /// While an answer is on its way neither button answers.
  bool _busy = false;

  /// One id per answer to exactly this list, so a second try after a lost
  /// reply is the first one again.
  final _requestIds = <(String, bool), String>{};

  /// What became of it, and what still waits for somebody else.
  static String _outcome(AppLocalizations l10n, String name, StuckSettlement? settled, {required bool book}) => [
    if (settled == null || settled.settled > 0)
      if (book) l10n.stuckDecisionsBooked(name) else l10n.stuckDecisionsDropped(name),
    if (settled != null && settled.stayed > 0)
      if (settled.waitsFor.isEmpty)
        l10n.stuckDecisionsStayed(settled.stayed)
      else
        l10n.stuckDecisionsStayedFor(settled.stayed, settled.waitsFor.join(', ')),
  ].join(' ');

  /// Books or drops what the card shows. The list is read again either way: a
  /// refusal means it changed.
  Future<void> _settle(String workspaceId, String name, {required bool book}) async {
    final l10n = context.l10n;
    final container = ProviderScope.containerOf(context, listen: false);
    final requestId = _requestIds.putIfAbsent((widget.stuck.revision, book), newRequestId);
    setState(() => _busy = true);
    StuckSettlement? settled;
    final done = await runGuarded(
      context,
      domain: 'events',
      message: 'settling what was never booked failed',
      requestId: requestId,
      errorText: l10n.stuckDecisionsNotDone,
      action: () async => settled = await ref
          .read(eventRepositoryProvider)
          .settleStuckDecision(workspaceId, widget.stuck, book: book, requestId: requestId),
    );
    if (mounted) {
      if (done) {
        AppSnack.success(context, _outcome(l10n, name, settled, book: book));
      }
      setState(() => _busy = false);
    }
    container
      ..invalidate(eventsProvider)
      ..invalidate(memberStatementProvider)
      ..invalidate(_stuckDecisionsProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = switch (ref.watch(currentWorkspaceProvider)) {
      AsyncData(:final value) => value,
      _ => null,
    };
    if (workspace == null) return const SizedBox.shrink();
    final names = switch (ref.watch(memberNamesProvider)) {
      AsyncData(:final value) => value,
      _ => const <String, String>{},
    };
    final money = appFormatOf(context).moneyIn(workspace.currencyCode);
    final stuck = widget.stuck;
    final name = names[stuck.memberId] ?? '';
    final count = stuck.charges + stuck.payments;
    return Card(
      margin: const EdgeInsets.all(AppSpacing.md),
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stuck.charges > 0)
              Text(l10n.stuckChargesLine(stuck.charges, name, money.formatMinor(stuck.chargesMinor))),
            if (stuck.payments > 0)
              Text(l10n.stuckPaymentsLine(stuck.payments, name, money.formatMinor(stuck.paymentsMinor))),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              children: [
                TextButton(
                  key: ValueKey('stuck-drop-${stuck.memberId}'),
                  onPressed: _busy ? null : () => _settle(workspace.id, name, book: false),
                  child: Text(l10n.stuckDecisionsDrop(count)),
                ),
                FilledButton.tonal(
                  key: ValueKey('stuck-book-${stuck.memberId}'),
                  onPressed: _busy ? null : () => _settle(workspace.id, name, book: true),
                  child: Text(l10n.stuckDecisionsBook(count)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
