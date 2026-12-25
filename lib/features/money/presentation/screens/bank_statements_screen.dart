// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 -- the bank statements as one page, `/money/bank`: load the file
// the bank produces, then map each of its movements to what it settles. The
// first part is the statements (the file chosen or dropped, what the import
// came to, the statements imported so far); the second is the movements of
// the chosen statement, each with the invoice it may settle or the payment
// it is reconciled with. A statement just imported is chosen by itself, so
// the mapping follows the import without a search. With room the two parts
// stand side by side; on a phone the movements take the page and its close
// button returns to the statements. What an act came to is said in the
// page's own content, never in a notice that depends on what lies under it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/purchase.dart' show purchaseManagePermission;
import '../../providers/bank_statement_providers.dart';
import '../widgets/bank_lines_sheet.dart';
import '../widgets/bank_notice.dart';
import '../widgets/bank_statements_sheet.dart';

/// The width of the statements when the movements stand beside them.
const double _statementsWidth = 400;

/// The narrowest page that shows the statements and the movements side by
/// side; narrower, the movements take the page.
const double _besideFrom = 840;

/// The narrowest page on which the movements keep their own two panes (the
/// movements, and the open invoices of the chosen one) beside the statements.
const double _panesFrom = 1240;

/// The narrowest page on which the movements, taking it alone, keep those two panes: a tablet held upright.
const double _panesAloneFrom = 600;

class BankStatementsScreen extends ConsumerStatefulWidget {
  const BankStatementsScreen({super.key});

  @override
  ConsumerState<BankStatementsScreen> createState() => _BankStatementsScreenState();
}

class _BankStatementsScreenState extends ConsumerState<BankStatementsScreen> {
  /// The statement whose movements are shown to be mapped.
  String? _chosen;

  void _choose(String? id) => setState(() => _chosen = id);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final bar = pageBar(
      context,
      title: l10n.bankStatementsTitle,
      actions: [
        // The accounts the statements are imported into: their master data page.
        TextButton(
          key: const ValueKey('bank-page-accounts'),
          onPressed: () => context.go(Routes.moneyBankAccounts),
          child: Text(l10n.bankAccountsTitle),
        ),
      ],
    );
    if (workspace == null) return Scaffold(appBar: bar, body: const LoadingView());
    final owner = ref.watch(myMemberProvider).value?.isOwner ?? false;
    final held = {for (final p in ref.watch(myPermissionsProvider)) p.wireName};
    final canMatch = owner || held.contains(bankMatchPermission);
    final canReconcile = owner || held.contains(bankReconcilePermission);
    // #5201 -- a debit with nothing to match becomes a supplier's bill for who captures them.
    final canRecordBill = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.purchases) &&
        (owner || held.contains(purchaseManagePermission));
    // A statement just imported is the one to map: it is chosen by itself.
    ref.listen(bankNoticeProvider(workspace.id), (_, next) {
      final imported = next?.statementId;
      if (imported != null && mounted) _choose(imported);
    });
    final statements =
        ref.watch(bankStatementsProvider(workspace.id)).value ??
        const <StoredBankStatement>[]; // empty-ok: nothing read yet, nothing to open
    final chosen = statements.where((s) => s.id == _chosen).firstOrNull;
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, room) {
            // content-fit: the statements and the movements each keep a readable column
            final beside = room.maxWidth >= _besideFrom;
            final list = BankStatementsView(
              workspaceId: workspace.id,
              currency: workspace.currencyCode,
              canMatch: canMatch,
              canReconcile: canReconcile,
              onOpen: _choose,
              selectedId: chosen?.id,
            );
            final lines = chosen == null
                ? null
                : BankLinesView(
                    key: ValueKey('bank-page-lines-${chosen.id}'),
                    workspaceId: workspace.id,
                    statement: chosen,
                    canMatch: canMatch,
                    canReconcile: canReconcile,
                    canRecordBill: canRecordBill,
                    // content-fit: the movements' own two panes, alone or beside the statements
                    panes: room.maxWidth >= (beside ? _panesFrom : _panesAloneFrom),
                    onClose: () => _choose(null),
                  );
            if (beside) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: _statementsWidth, child: list),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child:
                        lines ??
                        Center(
                          child: Padding(
                            padding: const EdgeInsets.all(AppSpacing.xl),
                            child: Text(
                              l10n.bankPageChoose,
                              key: const ValueKey('bank-page-choose'),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ),
                  ),
                ],
              );
            }
            // On a phone the movements take the page; back returns to the statements.
            return PopScope(
              canPop: lines == null,
              onPopInvokedWithResult: (didPop, _) {
                if (!didPop) _choose(null);
              },
              child: lines ?? list,
            );
          },
        ),
      ),
    );
  }
}
