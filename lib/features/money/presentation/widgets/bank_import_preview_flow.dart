// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- a recognised bank file, read here, shown in its preview and imported from it: the account it lands on (or
// added, or the chosen one taught its name), each movement with what it may settle and whether it is already
// imported; then the import, and the statements and open names read again where the reconciliation happens.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/bank_import_preview.dart';
import '../../domain/bank/bank_file.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart';
import '../../domain/bank/bank_statement_fit.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/money_providers.dart';
import '../bank_account_words.dart';
import '../bank_labels.dart';
import 'bank_import_preview_sheet.dart';

/// Reads [bytes] as [format], shows what they will bring and imports them into [workspaceId] when the person says so.
Future<void> runBankImportPreview(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required List<int> bytes,
  required String fileName,
  required BankFileFormat format,
}) async {
  final l10n = context.l10n;
  final settings = ref.read(bankImportSettingsProvider);
  final BankStatement statement;
  try {
    statement = fitBankStatement(
      parseBankFile(bytes, format: format, limits: settings.limits),
    );
  } on BankFileException catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'bank file refused: $e',
      error: e,
      stackTrace: st,
    );
    AppSnack.error(
      context,
      bankFileRefusal(l10n, e, format: format, maxLines: settings.maxLines),
    );
    return;
  }
  final BankImportPreview preview;
  final List<BankAccount> active;
  try {
    final accounts = await ref.read(bankAccountsProvider(workspaceId).future);
    active = [
      for (final a in accounts)
        if (!a.archived) a,
    ];
    preview = previewBankImport(
      statement,
      accounts: active,
      earlier: await _earlierLines(ref, workspaceId, statement, active),
      open: openInvoices(
        await ref.read(invoicesProvider.future),
        await ref.read(invoiceMatchesProvider.future),
      ),
      windowDays: settings.matchWindowDays,
    );
  } on Object catch (e, st) {
    TraceLogger.instance.log(
      TraceLevel.info,
      'money',
      'the bank import preview could not be read',
      error: e,
      stackTrace: st,
    );
    if (context.mounted) AppSnack.error(context, l10n.bankImportFailed);
    return;
  }
  if (!context.mounted) return;
  String? done;
  final imported = await showAppFormSheet(
    context,
    bankImportPreviewSheet(
      context,
      preview: preview,
      accounts: active,
      onImport: (target) async {
        final into = await _accountFor(ref, workspaceId, statement, target);
        if (into.refusal case final r?) return r(l10n);
        final outcome = await ref
            .read(bankImportCommandsProvider)
            .importFile(
              workspaceId,
              bytes: bytes,
              fileName: fileName,
              format: format,
              settings: settings,
              into: (bankAccountId: into.id, csv: null),
            );
        if (outcome.accountRefused case final r?) {
          return bankAccountRefusalText(l10n, r);
        }
        if (outcome.refused case final r?) {
          return bankFileRefusal(
            l10n,
            r,
            format: format,
            maxLines: settings.maxLines,
          );
        }
        final result = outcome.result!;
        done = result.repeated
            ? l10n.bankImportRepeated
            : l10n.bankImported(result.created, result.known, result.review);
        return null;
      },
    ),
  );
  ref
    ..invalidate(bankStatementsProvider(workspaceId))
    ..invalidate(unattachedBankNamesProvider(workspaceId))
    ..invalidate(bankAccountsProvider(workspaceId));
  if (imported && done != null && context.mounted) {
    AppSnack.success(context, done!);
  }
}

/// The movements earlier statements of the account the file lands on hold, from those overlapping its period.
Future<List<StoredBankLine>> _earlierLines(
  WidgetRef ref,
  String workspaceId,
  BankStatement statement,
  List<BankAccount> accounts,
) async {
  final account = accounts
      .where((a) => a.knownBy(statement.account))
      .firstOrNull;
  if (account == null) return const [];
  final repository = ref.read(bankStatementRepositoryProvider);
  final statements = await repository.fetchStatements(workspaceId);
  final lines = <StoredBankLine>[];
  for (final s in statements) {
    if (!account.knownBy(s.account) ||
        s.to.isBefore(statement.from) ||
        s.from.isAfter(statement.to)) {
      continue;
    }
    lines.addAll(await repository.fetchLines(s.id));
  }
  return lines;
}

/// The account to import into: an existing one known by the file's account as it is, one taught that name, or a new
/// one known by it (the server then finds it by that name); or why it could not be saved.
Future<({String? id, String Function(AppLocalizations l10n)? refusal})>
_accountFor(
  WidgetRef ref,
  String workspaceId,
  BankStatement statement,
  BankImportTarget target,
) async {
  final commands = ref.read(bankAccountCommandsProvider);
  try {
    switch (target) {
      case ExistingBankAccount(:final account)
          when account.knownBy(statement.account):
        return (id: account.id, refusal: null);
      case ExistingBankAccount(:final account):
        await commands.addName(workspaceId, account, statement.account);
        return (id: account.id, refusal: null);
      case NewBankAccount():
        final iban =
            RegExp(r'^[A-Z]{2}\d{2}[A-Z0-9]{8,30}$').hasMatch(statement.account)
            ? statement.account
            : '';
        await commands.save(
          workspaceId,
          BankAccount(
            id: '',
            name: statement.account,
            iban: iban,
            identifiers: iban.isEmpty ? [statement.account] : const [],
            currency: statement.currency,
          ),
        );
        return (id: null, refusal: null);
    }
  } on BankAccountRefused catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'bank account for an import refused: $e',
      error: e,
      stackTrace: st,
    );
    return (id: null, refusal: (AppLocalizations l10n) => bankAccountRefusalText(l10n, e));
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'money',
      'bank account for an import not saved: $e',
      error: e,
      stackTrace: st,
    );
    return (id: null, refusal: (AppLocalizations l10n) => l10n.bankPreviewAccountFailed);
  }
}
