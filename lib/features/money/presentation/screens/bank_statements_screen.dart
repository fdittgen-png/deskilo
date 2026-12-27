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
//
// Asked for the movements still to match (`?match=1`, what a count of them
// opens), the page reads the statements again and begins with the work: one
// statement with work opens by itself, once; several stand first under their
// total (bank_work_view.dart).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/purchase.dart' show purchaseManagePermission;
import '../../providers/bank_statement_providers.dart';
import '../widgets/bank_lines_sheet.dart';
import '../widgets/bank_notice.dart';
import '../widgets/bank_statements_sheet.dart';
import '../widgets/bank_work_view.dart';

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

/// The page of the bank statements: load a file, then map its movements.
class BankStatementsScreen extends ConsumerStatefulWidget {
  const BankStatementsScreen({this.matching = false, super.key});

  /// The word of the address that asks for the movements still to match ([Routes.moneyBankToMatch]).
  static const matchQuery = 'match';

  /// Whether the page was opened to match what is left: the statements with work come first, and one alone opens itself.
  final bool matching;

  @override
  ConsumerState<BankStatementsScreen> createState() => _BankStatementsScreenState();
}

class _BankStatementsScreenState extends ConsumerState<BankStatementsScreen> {
  /// The statement whose movements are shown to be mapped.
  String? _chosen;

  /// Whether the work opened [_chosen] and not the person: back then leaves the page, which showed no list before it.
  bool _openedByWork = false;

  /// The business whose statements were read again for the work; null until then.
  String? _workOf;

  /// Whether the choice by the work was made, or the person chose before it: it is never made a second time.
  bool _workDecided = false;

  /// Follows the answers to the read for the work.
  ProviderSubscription<AsyncValue<List<StoredBankStatement>>>? _work;

  @override
  void initState() {
    super.initState();
    ref.listenManual(currentWorkspaceProvider, (_, next) => _askForWork(next.settled?.id), fireImmediately: true);
  }

  @override
  void didUpdateWidget(BankStatementsScreen old) {
    super.didUpdateWidget(old);
    if (!widget.matching || old.matching) return;
    // The address was changed on the open page: the work is asked for now.
    _workOf = null;
    _askForWork(ref.read(currentWorkspaceProvider).settled?.id);
  }

  /// Opens the movements of the statement [id], or none, because the person asked for it.
  void _choose(String? id) => setState(() {
    _chosen = id;
    _openedByWork = false;
    _workDecided = true;
  });

  /// Reads the statements of the business [id] again when the page is asked for the work: what was read for the count
  /// may be settled since.
  void _askForWork(String? id) {
    if (!widget.matching || id == null || id == _workOf) return;
    // After this frame: a provider is not read anew while the tree is built.
    scheduleMicrotask(() {
      if (!mounted || id == _workOf) return;
      _work?.close();
      setState(() {
        _workOf = id;
        _workDecided = false;
        _chosen = null;
      });
      // the page shows a failure of this read itself
      ref.refresh(bankStatementsProvider(id).future).ignore();
      _work = ref.listenManual(bankStatementsProvider(id), (_, next) {
        if (next.isCurrent) _decideWork(id, next.requireValue);
      }, fireImmediately: true);
    });
  }

  /// Opens the one statement of [all] that has work; with several, or with one that could not be read, the person chooses.
  void _decideWork(String workspaceId, List<StoredBankStatement> all) {
    if (_workDecided || !mounted) return;
    final work = all.withWork;
    setState(() {
      _workDecided = true;
      if (work.length != 1 || bankStatementsLeftOut(workspaceId)) return;
      _chosen = work.single.id;
      _openedByWork = true;
    });
  }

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
    final matching = widget.matching;
    if (matching && _workOf != workspace.id) return Scaffold(appBar: bar, body: const LoadingView());
    final read = ref.watch(bankStatementsProvider(workspace.id));
    // Nothing is said of the work before it was read for this visit.
    final waits = matching && !_workDecided && !read.hasError; // #4414 kept: the list shows the failure
    if (waits) return Scaffold(appBar: bar, body: const LoadingView());
    final statements = read.value ?? const <StoredBankStatement>[]; // empty-ok: nothing read yet, nothing to open
    final chosen = statements.where((s) => s.id == _chosen).firstOrNull;
    return Scaffold(
      appBar: bar,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, room) {
            // content-fit: the statements and the movements each keep a readable column
            final beside = room.maxWidth >= _besideFrom;
            final list = _statements(
              (id: workspace.id, currency: workspace.currencyCode),
              canMatch: canMatch,
              canReconcile: canReconcile,
              selectedId: chosen?.id,
            );
            final movements = chosen == null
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
                    toDoFirst: matching,
                    onClose: () => _choose(null),
                  );
            final lines = _withNext(workspace.id, chosen, read.settled, movements);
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
              canPop: lines == null || _openedByWork,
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

  /// The statements of the business [of], which keeps its books in that currency: those with work first when the page was asked for it, else under the import.
  Widget _statements(
    ({String id, String currency}) of, {
    required bool canMatch,
    required bool canReconcile,
    required String? selectedId,
  }) => widget.matching
      ? BankWorkView(
          workspaceId: of.id,
          currency: of.currency,
          canMatch: canMatch,
          onOpen: _choose,
          selectedId: selectedId,
        )
      : BankStatementsView(
          workspaceId: of.id,
          currency: of.currency,
          canMatch: canMatch,
          canReconcile: canReconcile,
          onOpen: _choose,
          selectedId: selectedId,
        );

  /// The [movements] of the statement [open], when the page was asked for the work under what comes next once nothing is
  /// left in it. [all] are the statements as last read, null while the answer cannot be relied on.
  Widget? _withNext(String workspaceId, StoredBankStatement? open, List<StoredBankStatement>? all, Widget? movements) {
    if (open == null || movements == null || !widget.matching) return movements;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (all != null && open.openCount == 0)
          BankWorkNext(next: all.withWork.firstOrNull, leftOut: bankStatementsLeftOut(workspaceId), onOpen: _choose),
        Expanded(child: movements),
      ],
    );
  }
}
