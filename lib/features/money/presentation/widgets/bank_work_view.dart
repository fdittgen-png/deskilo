// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The bank page asked for the movements still to match: the statements with
// work first, under their total, which is the number the person pressed;
// then the import and the statements that are complete. And what comes after
// the last movement of the statement a person has open.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/bank_statement_providers.dart';
import 'bank_import_flow.dart';
import 'bank_statement_row.dart';

/// The statements for a person who came to match what is left.
class BankWorkView extends ConsumerWidget {
  const BankWorkView({
    required this.workspaceId,
    required this.currency,
    required this.canMatch,
    required this.onOpen,
    this.selectedId,
    super.key,
  });

  final String workspaceId;
  final String currency;

  /// Whether the person may import a statement.
  final bool canMatch;

  /// Opens the movements of the statement of this id.
  final ValueChanged<String> onOpen;

  /// The statement open beside the list.
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // A failed read keeps no list from before: what it said was left may be settled by now.
    final read = ref.watch(bankStatementsProvider(workspaceId)).settledRead;
    final all = read.settled;
    final list = ListView(
      key: const ValueKey('bank-page-work'),
      padding: const EdgeInsets.all(AppSpacing.xl),
      children: [
        UnreadableRowsNotice.area(bankStatementsArea(workspaceId)),
        AsyncReadBody.part(
          key: const ValueKey('bank-statements-read'),
          value: read,
          onRetry: () => ref.invalidate(bankStatementsProvider(workspaceId)),
          data: (all) => _work(context, all),
        ),
        const Divider(height: AppSpacing.xl * 2),
        BankImportPart(workspaceId: workspaceId, currency: currency, canMatch: canMatch, onMap: onOpen),
        if (all != null && all.completed.isNotEmpty) ...[
          const Divider(height: AppSpacing.xl * 2),
          Text(
            l10n.bankWorkCompleted,
            key: const ValueKey('bank-work-completed'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final s in all.completed) _row(s),
        ],
      ],
    );
    if (!canMatch) return list;
    return BankImportDropZone(workspaceId: workspaceId, currency: currency, child: list);
  }

  /// The statements with work under their total, or that nothing is left.
  Widget _work(BuildContext context, List<StoredBankStatement> all) {
    final work = all.withWork;
    if (work.isEmpty) {
      // A statement this version cannot read may hold work: the notice above says so, and this page claims nothing.
      return bankStatementsLeftOut(workspaceId) ? const SizedBox.shrink() : const _NothingLeft();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // the very words of the task that was pressed, with the same count
        Text(
          context.l10n.attentionMatchBankLines(all.toDoCount),
          key: const ValueKey('bank-work-total'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        for (final s in work) _row(s),
      ],
    );
  }

  /// The statement [s] as a row that opens its movements.
  Widget _row(StoredBankStatement s) => BankStatementRow(
    workspaceId: workspaceId,
    statement: s,
    selected: s.id == selectedId,
    onOpen: () => onOpen(s.id),
  );
}

/// Says that no movement of any statement waits any more.
class _NothingLeft extends StatelessWidget {
  const _NothingLeft();

  @override
  Widget build(BuildContext context) => InlineBanner(
    key: const ValueKey('bank-work-none'),
    icon: Icons.check_circle_outline,
    text: context.l10n.bankWorkNone,
    severity: InlineBannerSeverity.info,
  );
}

/// Above the movements of a statement in which nothing is left: the next statement with work, or that there is none.
/// It only offers; the person has this statement open and leaves it when they want to.
class BankWorkNext extends StatelessWidget {
  const BankWorkNext({required this.next, required this.leftOut, required this.onOpen, super.key});

  /// The next statement with work; null when no statement read has any.
  final StoredBankStatement? next;

  /// Whether a statement could not be read, so that nobody can say that nothing is left.
  final bool leftOut;

  /// Opens the movements of the statement of this id.
  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final following = next;
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.xl, top: AppSpacing.xl, end: AppSpacing.xl),
      child: Semantics(
        liveRegion: true,
        child: following == null && !leftOut
            ? const _NothingLeft()
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InlineBanner(
                    key: const ValueKey('bank-work-statement-done'),
                    icon: Icons.check_circle_outline,
                    text: l10n.bankWorkStatementDone,
                    severity: InlineBannerSeverity.info,
                  ),
                  if (following != null) ...[
                    const FormGap(),
                    FilledButton.tonalIcon(
                      key: const ValueKey('bank-work-next'),
                      onPressed: () => onOpen(following.id),
                      icon: const Icon(Icons.arrow_forward),
                      label: Text(l10n.bankWorkNext(bankStatementName(context, following), following.openCount)),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}
