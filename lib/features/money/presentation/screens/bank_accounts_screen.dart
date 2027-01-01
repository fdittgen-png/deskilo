// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4496 -- Master data › Bank accounts: the accounts bank statements are imported into, each opened to edit it, a new one
// added, an account no longer used archived. Below them, the names earlier statements were imported under that no
// account carries yet: each is added to the names of its account, and its statements are then of that account.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/book_chart.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/book_profile_providers.dart';
import '../bank_account_words.dart';
import '../widgets/bank_account_sheet.dart';

class BankAccountsScreen extends ConsumerWidget {
  const BankAccountsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    // #4795 slice 3 -- a Records page: the accounts in a table, the worded "Add" in the bar; below them the names
    // no account carries yet
    return MasterListPage(
      title: l10n.bankAccountsTitle,
      intro: l10n.bankAccountsSubtitle,
      create: ListNew(
        key: const ValueKey('bank-account-add'),
        label: l10n.bankAccountAdd,
        onPressed: workspace == null
            ? null
            : () => _Editor.open(context, ref, workspace.id, workspace.currencyCode, null),
      ),
      actions: [HelpDot(l10n.bankAccountsTitle, anchor: MoneyHelpAnchor.moneyBankAccounts)],
      table: workspace == null
          ? const LoadingView()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  flex: 3,
                  child: _Accounts(workspaceId: workspace.id, currency: workspace.currencyCode),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    child: AsyncReadBody<List<UnattachedBankName>>.part(
                      value: ref.watch(unattachedBankNamesProvider(workspace.id)),
                      onRetry: () => ref.invalidate(unattachedBankNamesProvider(workspace.id)),
                      data: (names) =>
                          names.isEmpty ? const SizedBox.shrink() : _Unattached(workspaceId: workspace.id, names: names),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// The posting asset accounts of the business's book, when it keeps one: what an account books to.
List<BookAccount> _ledgerOf(WidgetRef ref) => [
  for (final a
      in ref.read(bookChartProvider).settled?.accounts ??
          const <BookAccount>[]) // empty-ok: no book, no ledger account to pick
    if (a.type == AccountType.asset && a.isPosting) a,
];

/// The editor of an account, opened from the page.
abstract final class _Editor {
  static Future<void> open(
    BuildContext context,
    WidgetRef ref,
    String workspaceId,
    String currency,
    BankAccount? account,
  ) async {
    final l10n = context.l10n;
    final commands = ref.read(bankAccountCommandsProvider);
    final attached = await showBankAccountSheet(
      context,
      account: account,
      currency: currency,
      ledger: _ledgerOf(ref),
      save: (a) => commands.save(workspaceId, a),
    );
    if (attached == null) return;
    ref
      ..invalidate(bankAccountsProvider(workspaceId))
      ..invalidate(unattachedBankNamesProvider(workspaceId))
      ..invalidate(bankStatementsProvider(workspaceId));
    if (context.mounted) AppSnack.success(context, l10n.bankAccountSaved(attached));
  }
}

/// The accounts as a records table: name, IBAN, currency and whether archived; a row opens its account to edit it.
class _Accounts extends ConsumerWidget {
  const _Accounts({required this.workspaceId, required this.currency});

  final String workspaceId;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = ref.watch(bankAccountsProvider(workspaceId));
    void open(BankAccount a) {
      if (!a.archived) unawaited(_Editor.open(context, ref, workspaceId, currency, a));
    }

    List<RecordAction<BankAccount>> actions(BankAccount a) => [
      if (!a.archived)
        RecordAction(
          id: 'archive',
          label: l10n.bankAccountArchive,
          icon: Icons.archive_outlined,
          onRun: (a) async {
            await ref.read(bankAccountCommandsProvider).archive(workspaceId, a.id);
            ref.invalidate(bankAccountsProvider(workspaceId));
          },
        ),
    ];
    return RecordsTable<BankAccount>(
      tableId: 'bank-accounts',
      rows: read.recordRows,
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(bankAccountsProvider(workspaceId)),
      keyOf: (a) => a.id,
      nameOf: (a) => a.name,
      searchText: (a) => '${a.name} ${a.iban} ${a.currency}',
      onOpen: open,
      empty: Center(child: Text(l10n.bankAccountsNone, key: const ValueKey('bank-accounts-none'))),
      chips: [
        RecordChip(id: 'in-use', label: l10n.masterListInUse, keeps: (a) => !a.archived),
        RecordChip(id: 'archived', label: l10n.bankAccountArchived, keeps: (a) => a.archived),
      ],
      columns: [
        RecordColumn(
          id: 'name',
          label: l10n.bankAccountName,
          flex: 3,
          hideable: false,
          sortKey: (a) => a.name,
          cell: (_, a) => Text(a.name, key: ValueKey('bank-account-open-${a.id}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'iban', label: l10n.paymentInstructionsIbanTitle, kind: RecordColumnKind.documentNumber, rank: 1, flex: 4, cell: (_, a) => Text(a.iban)),
        RecordColumn(id: 'currency', label: l10n.bankAccountCurrency, rank: 2, sortKey: (a) => a.currency, cell: (_, a) => Text(a.currency)),
        RecordColumn(
          id: 'state',
          label: l10n.masterListState,
          kind: RecordColumnKind.state,
          rank: 0,
          staysBeside: false,
          cell: (_, a) => Text(a.archived ? l10n.bankAccountArchived : ''),
        ),
      ],
      rowActions: actions,
      cardBuilder: (context, a) => RecordCard<BankAccount>(
        key: ValueKey('bank-account-open-${a.id}'),
        row: a,
        title: a.name,
        subtitle: [if (a.iban.isNotEmpty) a.iban, a.currency, if (a.archived) l10n.bankAccountArchived].join(' · '),
        actions: actions(a),
        keyOf: (action) => ValueKey('bank-account-${action.id}-${a.id}'),
      ),
    );
  }
}

class _Unattached extends ConsumerWidget {
  const _Unattached({required this.workspaceId, required this.names});

  final String workspaceId;
  final List<UnattachedBankName> names;

  /// Adds [name] to the names of the account the person picks: its statements are then of that account.
  Future<void> _assign(BuildContext context, WidgetRef ref, UnattachedBankName name) async {
    final accounts = [
      for (final a in await ref.read(bankAccountsProvider(workspaceId).future))
        if (!a.archived && a.currency == name.currency) a,
    ];
    if (!context.mounted) return;
    if (accounts.isEmpty) {
      AppSnack.error(context, context.l10n.bankImportNeedsAccount);
      return;
    }
    final account = await showAppDialog<BankAccount>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text(context.l10n.bankUnattachedAssign),
        children: [
          for (final a in accounts)
            SimpleDialogOption(
              key: ValueKey('bank-unattached-to-${a.id}'),
              onPressed: () => Navigator.of(context).pop(a),
              child: Text(a.name),
            ),
        ],
      ),
    );
    if (account == null || !context.mounted) return;
    // the account, known by one more name
    try {
      final attached = await ref.read(bankAccountCommandsProvider).addName(workspaceId, account, name.name);
      ref
        ..invalidate(bankAccountsProvider(workspaceId))
        ..invalidate(unattachedBankNamesProvider(workspaceId))
        ..invalidate(bankStatementsProvider(workspaceId));
      if (context.mounted) AppSnack.success(context, context.l10n.bankAccountSaved(attached));
    } on BankAccountRefused catch (e, st) {
      TraceLogger.instance.log(
        TraceLevel.info,
        'money',
        'a bank import name not added to an account',
        error: e,
        stackTrace: st,
      );
      if (context.mounted) AppSnack.error(context, bankAccountRefusalText(context.l10n, e, account: account));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Column(
      key: const ValueKey('bank-unattached'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.bankUnattachedTitle, style: theme.textTheme.titleMedium),
        Text(l10n.bankUnattachedHint, style: theme.textTheme.bodySmall),
        const FormGap.small(),
        for (final n in names)
          ListTile(
            key: ValueKey('bank-unattached-${n.name}'),
            title: Text(l10n.bankUnattachedRow(n.name, n.currency, n.statements)),
            trailing: TextButton(
              key: ValueKey('bank-unattached-assign-${n.name}'),
              onPressed: () => _assign(context, ref, n),
              child: Text(l10n.bankUnattachedAssign),
            ),
          ),
      ],
    );
  }
}
