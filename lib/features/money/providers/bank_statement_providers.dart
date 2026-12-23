// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the bank statements of a space and the movements of each.
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/unreadable_rows.dart';
import '../../../core/privacy/recording_providers.dart';
import '../../../core/settings/active_settings.dart';
import '../application/bank_account_commands.dart';
import '../application/bank_import_commands.dart';
import '../application/bank_import_preview.dart';
import '../application/bank_reconciliation_reader.dart';
import '../application/bank_request_ids.dart';
import '../data/supabase_bank_account_repository.dart';
import '../data/supabase_bank_statement_repository.dart';
import '../domain/bank/bank_import_settings.dart';
import '../domain/bank/bank_match.dart';
import '../domain/bank/bank_records.dart';
import 'credit_providers.dart';
import 'money_providers.dart';
import 'recorded_bank_lines.dart';

// Shared workspace context needed by bank report consumers.
export '../../workspace/domain/workspace_feature.dart' show WorkspaceFeature;
export '../../workspace/providers/workspace_providers.dart'
    show currentWorkspaceId, currentWorkspaceProvider, enabledFeaturesSyncProvider, kindFirstSessionOfferProvider, mayManageBillingProvider,
        myMemberProvider, myPermissionsProvider, readyWorkspaceContextProvider;

part 'bank_statement_providers.g.dart';

@Riverpod(keepAlive: true)
BankStatementRepository bankStatementRepository(Ref ref) =>
    SupabaseBankStatementRepository(ref.watch(moneyClientProvider));

/// The report reads bank data through the existing authorized repository.
final bankReconciliationReaderProvider = Provider<BankReconciliationReader>(
  (ref) => BankReconciliationReader(ref.watch(bankStatementRepositoryProvider)),
  name: 'bankReconciliationReaderProvider',
);

/// The request ids of bank decisions not answered yet. They outlive the page, so a second try after a lost connection
/// is the same request; another repository, as after a change of account, starts anew.
final _bankRequestIdsProvider = Provider<BankRequestIds>((ref) {
  ref.watch(bankStatementRepositoryProvider);
  return BankRequestIds();
}, name: 'bankRequestIdsProvider');

@riverpod
BankImportCommands bankImportCommands(Ref ref) => BankImportCommands(
  ref.watch(bankStatementRepositoryProvider),
  requests: ref.watch(_bankRequestIdsProvider),
);

/// The bounds a file is read under and the suggestion window, from the
/// active space's settings.
@riverpod
BankImportSettings bankImportSettings(Ref ref) =>
    BankImportSettings.fromSettings(ref.watch(activeSettingsProvider));

/// The statements of one space, newest period first.
@riverpod
Future<List<StoredBankStatement>> bankStatements(Ref ref, String workspaceId) =>
    ref.watch(bankStatementRepositoryProvider).fetchStatements(workspaceId);

/// The movements of one statement, in the file's order.
///
/// The pages read them here, so a recording hides the people they name here. What imports, matches or reports reads
/// the repository and keeps the server's own words.
@riverpod
Future<List<StoredBankLine>> bankStatementLines(Ref ref, String statementId) async {
  final recording = ref.watch(recordingPrivacyProvider);
  final lines = await ref.watch(bankStatementRepositoryProvider).fetchLines(statementId);
  return recording ? [for (final line in lines) recordingBankLine(line)] : lines;
}

/// The work list of one statement: its movements with what each may
/// settle, matched once per load against the space's open invoices.
@riverpod
Future<BankWorkList> bankWorkList(Ref ref, String statementId) async {
  // Every dependency is registered before the first await.
  final lines = ref.watch(bankStatementLinesProvider(statementId).future);
  final invoices = ref.watch(invoicesProvider.future);
  final matches = ref.watch(invoiceMatchesProvider.future);
  final window = ref.watch(bankImportSettingsProvider).matchWindowDays;
  return BankWorkList(
    await lines,
    openInvoices(await invoices, await matches),
    windowDays: window,
  );
}

/// #3913 — whether the last read of [workspaceId]'s statements left one out
/// (a statement this version cannot read): a figure summed over them is then
/// a lower bound.
bool bankStatementsLeftOut(String workspaceId) =>
    UnreadableRows.instance.count(bankStatementsArea(workspaceId)) > 0;

// #4496 -- the bank accounts of a business, and the names statements were imported under that no account carries.
/// Where the bank accounts live: the server's; the Demo its own.
final bankAccountRepositoryProvider = Provider<BankAccountRepository>(
  (ref) => SupabaseBankAccountRepository(ref.watch(moneyClientProvider)),
  name: 'bankAccountRepositoryProvider',
);

/// The accounts of a business, active first, by name: what the import picks from and the Master data card counts.
final bankAccountsProvider = FutureProvider.autoDispose.family<List<BankAccount>, String>(
  (ref, workspaceId) => ref.watch(bankAccountRepositoryProvider).accounts(workspaceId),
  retry: (_, _) => null,
);

/// The names earlier statements were imported under that no account carries yet.
final unattachedBankNamesProvider = FutureProvider.autoDispose.family<List<UnattachedBankName>, String>(
  (ref, workspaceId) => ref.watch(bankAccountRepositoryProvider).unattached(workspaceId),
  retry: (_, _) => null,
);

/// #5201 -- the bank lines of a purchase: the debit it was recorded from and the lines that paid it.
final purchaseBankLinesProvider = FutureProvider.autoDispose
    .family<PurchaseBankLines, ({String workspaceId, String purchaseId})>(
      (ref, key) => ref.watch(bankStatementRepositoryProvider).fetchPurchaseLines(key.workspaceId, key.purchaseId),
      retry: (_, _) => null,
    );

/// #4496 -- what is done to the bank accounts.
final bankAccountCommandsProvider = Provider<BankAccountCommands>(
  (ref) => BankAccountCommands(ref.watch(bankAccountRepositoryProvider)),
  name: 'bankAccountCommandsProvider',
);

/// #5067 -- what a bank file's preview reads and decides.
final bankImportPreviewCommandsProvider = Provider<BankImportPreviewCommands>(
  (ref) => BankImportPreviewCommands(ref.watch(bankStatementRepositoryProvider), ref.watch(bankAccountRepositoryProvider)),
  name: 'bankImportPreviewCommandsProvider',
);
