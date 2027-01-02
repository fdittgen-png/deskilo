// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/policy_read.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../auth/providers/auth_providers.dart';
import '../../workspace/providers/workspace_providers.dart' show memberNamesAsSentProvider;
import '../domain/bank/bank_records.dart' show BankRowsUnreadable;
import '../domain/bank/reconciliation_report.dart';
import '../domain/seller_address.dart';
import '../providers/bank_statement_providers.dart';
import '../providers/money_providers.dart';
import 'bank_reconciliation_words.dart';
import 'invoice_documents.dart';
import 'report_actions.dart';

/// Fetches again through the authorized bank read path before opening a
/// report. Workspace changes and read refusals do not become empty reports.
class BankReconciliationActions {
  const BankReconciliationActions(this.context, this.ref);
  final BuildContext context;
  final WidgetRef ref;

  Future<void> show({
    required String workspaceId,
    required String statementId,
    required String title,
  }) async {
    final actorState = ref.read(authStateProvider);
    // #4414 kept: a command's precondition, not a view
    if (actorState.isLoading || actorState.hasError) {
      throw StateError('account unavailable');
    }
    final actor = actorState.value;
    bool sameScope() {
      final currentActor = ref.read(authStateProvider);
      final currentWorkspace = ref.read(currentWorkspaceProvider);
      return !currentActor.isLoading &&
          !currentActor.hasError && // #4414 kept: scope check
          currentActor.value == actor &&
          !currentWorkspace.isLoading &&
          !currentWorkspace.hasError && // #4414 kept: scope check
          currentWorkspace.value?.id == workspaceId;
    }

    final reader = ref.read(bankReconciliationReaderProvider);
    final BankReconciliationReport report;
    try {
      report = await reader.read(
        workspaceId: workspaceId,
        statementId: statementId,
        accounts: await ref.read(bankAccountsProvider(workspaceId).future),
        sourceLimits: ref.read(bankImportSettingsProvider).limits,
      );
    } on BankRowsUnreadable catch (caught, caughtStack) {
      TraceLogger.instance.log(TraceLevel.info, 'money', 'bank_reconciliation_actions: BankRowsUnreadable handled', error: caught, stackTrace: caughtStack);
      // #3913 — a report never leaves a movement out: refused, with what
      // to do next.
      if (context.mounted) {
        AppSnack.error(context, context.l10n.bankReconUnreadable);
      }
      return;
    }
    // #3742 — the letter is printed with the owner's template, read.
    await readPolicy(
      ref,
      invoicePdfTemplateProvider,
      invoicePdfTemplateProvider.future,
    );
    // the page shows the names as soon as they are there; a paper is made once, so it waits for them
    final names = await ref.read(memberNamesAsSentProvider);
    if (!context.mounted) return;
    final words = bankReconciliationWordsOf(context.l10n, names: names);
    final workspaceState = ref.read(currentWorkspaceProvider);
    final workspace = workspaceState.value;
    if (!sameScope() || workspace == null) {
      throw StateError('workspace changed while reading bank statement');
    }
    final content = bankReconciliationContent(report, words, appFormatOf(context));
    final data = <String, Object?>{
      'workspace': workspace.name,
      'workspace_address': sellerAddressOf(workspace: workspace),
      ...content.data,
    };
    final letter = prepareLetter(
      context,
      ref,
      letter: PrintedLetter(kind: 'bank_reconciliation', title: title, mandatoryNotices: content.notices),
      data: data,
    );
    await runReportActions(
      context,
      ref,
      keyPrefix: 'bank-reconciliation-report',
      document: SheetDocument(
        view: () => sameScope() ? letter : null,
        file: () {
          if (!sameScope()) {
            throw StateError('workspace changed while opening bank report');
          }
          return preparedLetterPdf(ref, letter);
        },
      ),
    );
  }
}
