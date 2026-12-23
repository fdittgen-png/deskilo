// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5067 -- a recognised bank file, read here, shown in its preview and imported from it: the account it lands on (or
// added, or the chosen one taught its name), each movement with what it may settle and whether it is already
// imported; then the import, and the statements and open names read again where the reconciliation happens.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/problem_report.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/scoped_form_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/bank_import_commands.dart';
import '../../application/bank_import_preview.dart';
import '../../domain/bank/bank_file.dart';
import '../../domain/bank/bank_match.dart';
import '../../domain/bank/bank_records.dart';
import '../../domain/bank/bank_statement.dart';
import '../../domain/bank/bank_statement_fit.dart';
import '../../providers/bank_statement_providers.dart';
import '../../providers/money_providers.dart';
import '../../providers/recorded_bank_lines.dart';
import '../bank_account_words.dart';
import '../bank_labels.dart';
import 'bank_import_preview_sheet.dart';
import 'bank_notice.dart';

/// One recognised file of [workspaceId], from its preview to its import.
class BankImportPreviewFlow {
  const BankImportPreviewFlow(this._ref, {required this.workspaceId});

  final WidgetRef _ref;
  final String workspaceId;

  /// #5136 -- where every outcome is said: in the statements' own content, never in a snackbar under their sheet.
  BankNoticeController get _notice => _ref.read(bankNoticeProvider(workspaceId).notifier);

  /// Reads [bytes] as [format], shows what they will bring and imports them when the person says so.
  Future<void> run(
    BuildContext context, {
    required List<int> bytes,
    required String fileName,
    required BankFileFormat format,
    BankQifReading? qif,
  }) async {
    final l10n = context.l10n;
    final settings = _ref.read(bankImportSettingsProvider);
    final BankStatement statement;
    try {
      statement = fitBankStatement(
        parseBankFile(bytes, format: format, limits: settings.limits, qif: qif),
      );
    } on BankFileException catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'bank file refused: $e',
        error: e,
        stackTrace: st,
      );
      _notice.failed(bankFileRefusal(l10n, e, format: format, maxLines: settings.maxLines));
      return;
    }
    final BankImportPreview preview;
    final List<BankAccount> active;
    // while filming the sheet shows invented texts; the import below sends the file itself
    final BankImportPreview shown;
    try {
      final accounts = await _ref.read(
        bankAccountsProvider(workspaceId).future,
      );
      active = [
        for (final a in accounts)
          if (!a.archived) a,
      ];
      preview = await _ref
          .read(bankImportPreviewCommandsProvider)
          .preview(
            workspaceId,
            statement,
            accounts: active,
            open: openInvoices(
              await _ref.read(invoicesProvider.future),
              await _ref.read(invoiceMatchesProvider.future),
            ),
            windowDays: settings.matchWindowDays,
          );
      shown = _ref.read(recordingPrivacyProvider)
          ? recordingBankPreview(preview, suppliers: await _ref.read(recordedSupplierPartiesProvider(workspaceId).future))
          : preview;
    } on Object catch (e, st) {
      TraceLogger.instance.log(
        TraceLevel.info,
        'money',
        'the bank import preview could not be read',
        error: e,
        stackTrace: st,
      );
      if (context.mounted) {
        _notice.failed(guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.bankImportReadFailed)));
      }
      return;
    }
    if (!context.mounted) return;
    String? done;
    String? statementId;
    final imported = await showScopedFormSheet(
      context,
      (sheetRef) => bankImportPreviewSheet(
        l10n,
        preview: shown,
        accounts: active,
        onImport: (target) async {
          final result = await _import(sheetRef, l10n, (
            statement: statement,
            bytes: bytes,
            fileName: fileName,
            format: format,
            qif: qif,
          ), target);
          done = result.done;
          statementId = result.statementId;
          return result.refusal;
        },
      ),
    );
    _ref
      ..invalidate(bankStatementsProvider(workspaceId))
      ..invalidate(unattachedBankNamesProvider(workspaceId))
      ..invalidate(bankAccountsProvider(workspaceId));
    if (imported && done != null && context.mounted) _notice.done(done!, statementId: statementId);
  }

  /// Imports the file into [target]: what to say when done and the statement it made, or the sentence of its refusal.
  Future<({String? done, String? refusal, String? statementId})> _import(
    WidgetRef ref,
    AppLocalizations l10n,
    _Upload upload,
    BankImportTarget target,
  ) async {
    final (:statement, :bytes, :fileName, :format, :qif) = upload;
    final settings = ref.read(bankImportSettingsProvider);
    final String? accountId;
    try {
      accountId = await ref
          .read(bankImportPreviewCommandsProvider)
          .accountFor(workspaceId, statement, target);
    } on BankAccountRefused catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'bank account for an import refused: $e',
        error: e,
        stackTrace: st,
      );
      return (done: null, refusal: bankAccountRefusalText(l10n, e), statementId: null);
    } on Object catch (e, st) {
      TraceLogger.instance.warn(
        'money',
        'bank account for an import not saved: $e',
        error: e,
        stackTrace: st,
      );
      return (done: null, refusal: guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.bankPreviewAccountFailed)), statementId: null);
    }
    // #5136 -- a save that fails (no connection, a right or a flag refused, a validation held) is a sentence of the
    // form, which can be sent again
    BankImportOutcome? answered;
    final problem = await guardSave(
      domain: 'money',
      message: 'bank statement import failed',
      problem: (e) => guardedFailureText(l10n, e, otherwise: causeUnknown(l10n, l10n.bankImportFailed)),
      action: () async => answered = await ref
          .read(bankImportCommandsProvider)
          .importFile(
            workspaceId,
            bytes: bytes,
            fileName: fileName,
            format: format,
            settings: settings,
            into: (bankAccountId: accountId, csv: null, qif: qif),
          ),
    );
    if (problem != null) return (done: null, refusal: problem, statementId: null);
    final outcome = answered!;
    if (outcome.accountRefused case final r?) {
      return (done: null, refusal: bankAccountRefusalText(l10n, r), statementId: null);
    }
    if (outcome.refused case final r?) {
      return (
        done: null,
        refusal: bankFileRefusal(
          l10n,
          r,
          format: format,
          maxLines: settings.maxLines,
        ),
        statementId: null,
      );
    }
    return (
      done: bankImportedText(l10n, outcome.result!, originalLost: outcome.originalLost),
      refusal: null,
      statementId: outcome.result!.statementId,
    );
  }
}

/// The file being imported: what was read from it and the bytes kept as its original.
typedef _Upload = ({
  BankStatement statement,
  List<int> bytes,
  String fileName,
  BankFileFormat format,
  BankQifReading? qif,
});
