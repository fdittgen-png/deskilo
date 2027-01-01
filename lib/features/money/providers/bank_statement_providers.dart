// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 — the bank statements of a space and the movements of each.
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/data/unreadable_rows.dart';
import '../../../core/privacy/recording_privacy.dart' show recordingName;
import '../../../core/privacy/recording_providers.dart';
import '../../../core/settings/active_settings.dart';
import '../../../core/trace/trace_logger.dart';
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
import 'recorded_suppliers.dart' show recordingSupplierKeys;
import 'supplier_providers.dart' show supplierRepositoryProvider;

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
  shownRefusal: ref.watch(recordingPrivacyProvider) ? recordingBankRefusal : (refusal) => refusal,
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

/// The work list of one statement: its movements with what each may
/// settle, matched once per load against the space's open invoices.
@riverpod
Future<BankWorkList> bankWorkList(Ref ref, String statementId) async {
  // Every dependency is registered before the first await.
  final recording = ref.watch(recordingPrivacyProvider);
  final lines = ref.watch(bankStatementRepositoryProvider).fetchLines(statementId);
  final invoices = ref.watch(invoicesProvider.future);
  final matches = ref.watch(invoiceMatchesProvider.future);
  final window = ref.watch(bankImportSettingsProvider).matchWindowDays;
  // the statement is one of the business that is open; its arrival does not match all again
  final business = recording ? openBusinessId(ref) : null;
  final suppliers = business == null ? null : ref.watch(recordedSupplierPartiesProvider(business).future);
  final read = await lines;
  final billed = await invoices;
  final work = BankWorkList(read, openInvoices(billed, await matches), windowDays: window);
  // Matched on the bank's own words first: a recording changes what is shown, never what is suggested.
  return recording
      ? recordingBankWork(work, memberOfInvoice: {for (final i in billed) i.id: i.memberId}, suppliers: await suppliers ?? const {})
      : work;
}

/// What an equal movement ended as last time, for each open movement of a statement: read once for all of them.
final bankLastTimeProvider = FutureProvider.autoDispose.family<Map<String, BankLastTime>, String>(
  (ref, statementId) => ref.watch(bankStatementRepositoryProvider).fetchLastTime(statementId),
  retry: (_, _) => null,
  name: 'bankLastTimeProvider',
);

/// The account of the books a movement booked as own money goes to: read anew each time its page opens.
final bankOwnMoneyAccountProvider = FutureProvider.autoDispose.family<BankOwnAccount, String>(
  (ref, lineId) => ref.watch(bankStatementRepositoryProvider).fetchOwnMoneyAccount(lineId),
  retry: (_, _) => null,
  name: 'bankOwnMoneyAccountProvider',
);

/// What the invented name of each supplier of a business is made from while the app is being filmed, by the name the bank
/// writes. Suppliers that cannot be read, as by whoever may not see them, leave each movement its own invented name.
final recordedSupplierPartiesProvider = FutureProvider.autoDispose.family<Map<String, String>, String>((ref, workspaceId) async {
  try {
    final repository = ref.watch(supplierRepositoryProvider);
    final (suppliers, links) = await (repository.fetchSuppliers(workspaceId), repository.fetchPartyMembers(workspaceId)).wait;
    return recordingSupplierParties(suppliers, recordingSupplierKeys(links));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'suppliers not read for the bank movements while filming', error: e, stackTrace: st);
    return const {};
  }
}, retry: (_, _) => null, name: 'recordedSupplierPartiesProvider');

/// [read] as a page of [workspaceId] shows it, for records that know a supplier by its name alone: the server's own words,
/// and while the app is being filmed what [invent] makes of them. The function handed to [invent] gives each true name the
/// one the supplier's own page shows, and a name no supplier has one of its own. A read that fails fails here with the
/// same error.
Future<T> shownWithSupplierNames<T>(
  Ref ref,
  String workspaceId,
  Future<T> read,
  T Function(T sent, String Function(String name) named) invent,
) {
  if (!ref.watch(recordingPrivacyProvider)) return read;
  final parties = ref.watch(recordedSupplierPartiesProvider(workspaceId).future);
  return read.then((sent) async {
    final known = await parties;
    return invent(sent, (name) => recordingName(recordingPartyKey(known, name), name));
  });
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
  name: 'bankAccountsProvider',
);

/// The names earlier statements were imported under that no account carries yet.
final unattachedBankNamesProvider = FutureProvider.autoDispose.family<List<UnattachedBankName>, String>(
  (ref, workspaceId) => ref.watch(bankAccountRepositoryProvider).unattached(workspaceId),
  retry: (_, _) => null,
  name: 'unattachedBankNamesProvider',
);

/// #5201 -- the bank lines of a purchase: the debit it was recorded from and the lines that paid it.
final purchaseBankLinesProvider = FutureProvider.autoDispose
    .family<PurchaseBankLines, ({String workspaceId, String purchaseId})>(
      (ref, key) async {
        final recording = ref.watch(recordingPrivacyProvider);
        final suppliers = recording ? ref.watch(recordedSupplierPartiesProvider(key.workspaceId).future) : null;
        final lines = await ref.watch(bankStatementRepositoryProvider).fetchPurchaseLines(key.workspaceId, key.purchaseId);
        return recording ? recordingPurchaseBankLines(lines, suppliers: await suppliers ?? const {}) : lines;
      },
      retry: (_, _) => null,
      name: 'purchaseBankLinesProvider',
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
