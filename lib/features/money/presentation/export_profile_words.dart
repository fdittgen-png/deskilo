// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Why the numbers of an accounting export profile were not kept, in words: on
// the page that keeps them, and after a DATEV export that was to keep them.
import '../../../l10n/app_localizations.dart';
import '../application/accounting_export_profile_commands.dart';

/// What the refusal of a change to an export profile says.
String exportProfileProblemText(AppLocalizations l10n, AccountingExportProfileProblem problem) => switch (problem) {
  AccountingExportProfileProblem.consultantNumber => l10n.accountingExportProfileConsultantInvalid,
  AccountingExportProfileProblem.clientNumber => l10n.accountingExportProfileClientInvalid,
  AccountingExportProfileProblem.accountLength => l10n.accountingExportProfileAccountLengthInvalid,
  AccountingExportProfileProblem.accountBase => l10n.accountingExportProfileAccountBaseInvalid,
  AccountingExportProfileProblem.costCentre => l10n.accountingExportProfileCostCentreInvalid,
  AccountingExportProfileProblem.taken => l10n.accountingExportProfileTaken,
  AccountingExportProfileProblem.failed => l10n.accountingExportProfileSaveFailed,
};
