// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/policy_read.dart';
import '../../auth/providers/auth_providers.dart';
import '../../workspace/providers/workspace_providers.dart' show memberNamesAsSentProvider;
import '../domain/archive_bundle.dart' show textBytes;
import '../domain/bank/bank_records.dart' show bankStatementReaders;
import '../domain/seller_address.dart';
import '../providers/bank_statement_providers.dart';
import '../providers/money_providers.dart';
import 'bank_reconciliation_words.dart';
import 'invoice_documents.dart';
import 'prepared_letter.dart';

/// Archive members for statements whose recorded movement-date span overlaps
/// the year. This does not establish coverage of the year or a bank balance.
/// The caller checks the bank feature and reader permission; each server and
/// storage read also enforces its own authorization. Errors abort the archive.
class BankReconciliationArchive {
  const BankReconciliationArchive(this.context, this.ref);
  final BuildContext context;
  final WidgetRef ref;

  Future<Map<String, List<int>>> _members({
    required String workspaceId,
    required int year,
  }) async {
    final l10n = context.l10n;
    final title = l10n.bankReconTitle;
    final coverageNotice =
        [l10n.bankReconCoverage, l10n.bankReconBooksUnavailable, l10n.bankReconClearingUnavailable].join('\n');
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
    final limits = ref.read(bankImportSettingsProvider).limits;
    final accounts = await ref.read(bankAccountsProvider(workspaceId).future);
    final reports = await reader.readYear(
      workspaceId: workspaceId,
      year: year,
      accounts: accounts,
      sourceLimits: limits,
    );
    // #3742 — the letter is printed with the owner's template, read.
    await readPolicy(
      ref,
      invoicePdfTemplateProvider,
      invoicePdfTemplateProvider.future,
    );
    if (!context.mounted) {
      throw StateError('report context no longer available');
    }
    if (!sameScope()) throw StateError('workspace or account changed');
    final names = await ref.read(memberNamesAsSentProvider);
    if (!context.mounted) {
      throw StateError('report context no longer available');
    }
    final words = bankReconciliationWordsOf(l10n, names: names);
    final files = <String, List<int>>{
      'bank-reconciliation/coverage.txt': textBytes(coverageNotice),
    };
    for (final report in reports) {
      final statement = report.statement;
      if (!context.mounted) {
        throw StateError('report context no longer available');
      }
      final workspaceState = ref.read(currentWorkspaceProvider);
      final workspace = workspaceState.value;
      if (!sameScope() || workspace == null) {
        throw StateError('workspace changed while building bank report');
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
        letter: PrintedLetter(
          kind: 'bank_reconciliation',
          title: title,
          mandatoryNotices: content.notices,
        ),
        data: data,
      );
      final pdf = await preparedLetterPdf(ref, letter);
      if (!context.mounted) {
        throw StateError('report context no longer available');
      }
      if (!sameScope()) {
        throw StateError('workspace changed while rendering bank report');
      }
      if (pdf.bytes.isEmpty) throw StateError('bank report did not render');
      final path = 'bank-reconciliation/${safeFileSlug(statement.id)}.pdf';
      if (files.containsKey(path)) {
        throw StateError('bank report name collision');
      }
      files[path] = pdf.bytes;
    }
    return files;
  }

  /// The same gate as the bank statements entry; the server rechecks reads.
  @visibleForTesting
  static bool mayIncludeBankReconciliation({
    required bool featureOn,
    required bool owner,
    required Set<String> permissions,
  }) =>
      featureOn &&
      (owner || permissions.intersection(bankStatementReaders).isNotEmpty);

  /// Includes bank reports only for existing bank readers and the bank feature.
  /// The server independently checks every bank and original-file read.
  Future<Map<String, List<int>>> build({
    required String workspaceId,
    required int year,
  }) async {
    final l10n = context.l10n;
    final member = ref.read(myMemberProvider).value;
    final held = {for (final p in ref.read(myPermissionsProvider)) p.wireName};
    final mayRead = mayIncludeBankReconciliation(
      featureOn: ref
          .read(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.bankImport),
      owner: member?.isOwner ?? false,
      permissions: held,
    );
    if (!mayRead) {
      return {
        'bank-reconciliation/coverage.txt': textBytes(
          l10n.bankReconNotIncluded,
        ),
      };
    }
    return _members(workspaceId: workspaceId, year: year);
  }
}
