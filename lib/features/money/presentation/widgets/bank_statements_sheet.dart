// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the bank statements of the space: every imported file with its
// account, period and what is still waiting for a person, the door to
// import another, and to the movements of each.
// #5136 -- they are the first part of the bank page (`/money/bank`): the file
// is loaded here, and the statement it makes is opened beside to map its
// movements. The door's button goes to that page.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/form_sheet.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/scoped_messenger.dart';
import '../../domain/bank/bank_records.dart';
import '../../providers/bank_statement_providers.dart';
import '../bank_labels.dart';
import '../invoice_actions.dart' show savePdfToDownloads;
import 'bank_import_flow.dart';
import 'bank_lines_sheet.dart';
import 'bank_notice.dart';

/// The door to the bank statements, for those who read them: their page.
class BankStatementsButton extends StatelessWidget {
  const BankStatementsButton({super.key});

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    key: const ValueKey('bank-statements-button'),
    onPressed: () => context.go(Routes.moneyBank),
    icon: const Icon(Icons.account_balance_outlined),
    label: Text(context.l10n.bankStatementsTitle),
  );
}

@visibleForTesting
class BankStatementsView extends ConsumerWidget {
  const BankStatementsView({
    required this.workspaceId,
    required this.currency,
    required this.canMatch,
    required this.canReconcile,
    this.onOpen,
    this.selectedId,
    super.key,
  });

  final String workspaceId;
  final String currency;
  final bool canMatch;
  final bool canReconcile;

  /// #5136 -- on the bank page: opens the statement of this id beside the
  /// list, to map its movements. Null where the view stands alone: a
  /// statement then opens over it.
  final ValueChanged<String>? onOpen;

  /// The statement open beside the list, on the page.
  final String? selectedId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final statements = ref.watch(bankStatementsProvider(workspaceId));
    final day = appFormatOf(context).dates(DateShape.date);
    final onPage = onOpen != null;
    final titles = Theme.of(context).textTheme.titleMedium;
    final content = [
        if (onPage) ...[
          Text(l10n.bankPageLoadTitle, key: const ValueKey('bank-page-load'), style: titles),
          const FormGap(),
        ],
        Text(
          onPage ? l10n.bankPageLoadHint : l10n.bankStatementsIntro,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const FormGap(),
        if (canMatch) FilledButton.icon(
          key: const ValueKey('bank-import'),
          onPressed: () => BankImportFlow(
            ref,
            workspaceId: workspaceId,
            currency: currency,
          ).run(context),
          icon: const Icon(Icons.upload_file_outlined),
          label: Text(l10n.bankImportAction),
        ),
        // #5136 -- what the import did, or why it did not: here, where it is seen
        BankNoticeRegion(workspaceId: workspaceId, onMap: onOpen),
        const FormGap(),
        if (onPage) ...[
          const FormGap(),
          Text(l10n.bankPageStatements, style: titles),
        ],
        // #3913 — the statements this version could not read, counted.
        UnreadableRowsNotice.area(bankStatementsArea(workspaceId)),
        AsyncReadBody.part(
          key: const ValueKey('bank-statements-read'),
          value: statements,
          isEmpty: (all) => all.isEmpty,
          onRetry: () => ref.invalidate(bankStatementsProvider(workspaceId)),
          data: (all) => all.isEmpty
              ? Text(l10n.bankStatementsEmpty, key: const ValueKey('bank-statements-empty'))
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final s in all)
                      ListTile(
                        key: ValueKey('bank-statement-${s.id}'),
                        contentPadding: EdgeInsets.zero,
                        selected: s.id == selectedId,
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: Text(
                          l10n.bankStatementPeriod(
                            s.account,
                            day.format(s.from),
                            day.format(s.to),
                          ),
                        ),
                        subtitle: Text(
                          '${bankFormatLabel(l10n, s.format)} · '
                          '${l10n.bankStatementCounts(s.lineCount, s.openCount)}',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // #2380 — the file as it was imported.
                            if (s.sourceSha256.isNotEmpty)
                              IconButton(
                                key: ValueKey('bank-statement-original-${s.id}'),
                                tooltip: l10n.bankStatementOriginal,
                                icon: const Icon(Icons.download_outlined),
                                onPressed: () => _original(context, ref, s),
                              ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => onPage ? onOpen!(s.id) : _open(context, s),
                      ),
                  ],
                ),
        ),
    ];
    final Widget shell = onPage
        ? ListView(
            key: const ValueKey('bank-page-statements'),
            padding: const EdgeInsets.all(AppSpacing.xl),
            children: content,
          )
        : SheetShell(title: l10n.bankStatementsTitle, children: content);
    // #3623 — a bank file dropped onto the sheet is imported as a picked one.
    if (!canMatch) return shell;
    return BankImportDropZone(
      workspaceId: workspaceId,
      currency: currency,
      child: shell,
    );
  }

  Future<void> _original(
    BuildContext context,
    WidgetRef ref,
    StoredBankStatement s,
  ) async {
    final bytes =
        await ref.read(bankImportCommandsProvider).original(workspaceId, s);
    if (!context.mounted) return;
    await savePdfToDownloads(
      context,
      ref,
      bytes: bytes,
      fileName: s.fileName.isEmpty ? s.sourceSha256 : s.fileName,
    );
  }

  /// A statement's movements: a sheet on a phone; at the desk the whole
  /// window, in two panes (#3616).
  void _open(BuildContext context, StoredBankStatement s) {
    final desk = WindowClass.of(context).index >= WindowClass.expanded.index;
    final view = BankLinesView(
      workspaceId: workspaceId,
      statement: s,
      canMatch: canMatch,
      canReconcile: canReconcile,
      panes: desk,
    );
    if (!desk) {
      unawaited(
        showAppSheet<void>(
          context: context,
          isScrollControlled: true,
          builder: (_) => view,
        ),
      );
      return;
    }
    unawaited(
      showAppDialog<void>(
        context: context,
        builder: (_) => AppDialog.fullscreen(
          child: ScopedMessenger(child: Scaffold(body: SafeArea(child: view))),
        ),
      ),
    );
  }
}
