// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_sheet.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/accounting_capability.dart';
import '../../domain/accounting_export_formats.dart' show exportFormatOf;
import '../../domain/accounting_format.dart';
import '../../domain/accounting_targets_saft.dart';
import '../../domain/book_report.dart';
import '../accounting_export_refusals.dart';

/// What the sheet says of the till: above the [files], under the French sales report, and in the row of a file.
class ExportSheetTill {
  const ExportSheetTill({required this.files, required this.salesReport, this.notes = const {}});

  final Widget files;
  final Widget salesReport;

  /// What a file would not hold, by the id of its format.
  final Map<String, String> notes;
}

/// Picks the accounting export (#669).
///
/// The sheet's real job is not choosing a file type. It is making sure
/// nobody sends an authority something the app never claimed: each row
/// states what its file IS — the tax office's own format, something an
/// accountant imports and reviews, or a declared subset — because the
/// person tapping is rarely the person who will be asked to defend it.
///
/// Ordered by the registry: the country's regulatory file first when
/// there is one. Someone under audit is looking for one specific thing
/// and should not have to read past three alternatives to find it.
///
/// [tillSales] says which sales at the till are in no file of the list, and under the French sales report, which covers a
/// month of its own, the choice of that month with the sales it leaves out.
///
/// #2379 — [notices] are what the country's duty needs said before any
/// file is chosen (Denmark: a registered system, not a file).
Future<AccountingFormat?> showAccountingExportSheet(
  BuildContext context, {
  required List<AccountingFormat> formats,
  List<String> notices = const [],
  Map<String, FormatRefusal> refusals = const {},
  ValueChanged<ExportFix>? onFix,
  ExportSheetTill? tillSales,
}) async {
  if (formats.isEmpty) return null;
  final l10n = context.l10n;
  return showAppSheet<AccountingFormat>(
    context: context,
    showDragHandle: true,
    useSafeArea: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.only(
            left: AppSpacing.xl,
            right: AppSpacing.xl,
            bottom: AppSpacing.xl,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(children: [
                Expanded(
                  child: Text(
                    l10n.invoiceExportChoose,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                // #1393 — what each format may CLAIM is the whole
                // question here, and the sheet lists eight of them
                // without room to say it.
                HelpDot(
                  l10n.helpTopicAccounting,
                  anchor: HelpAnchor.invoicingAccountingExport,
                ),
              ]),
              const SizedBox(height: AppSpacing.lg),
              for (final notice in notices)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                  child: Text(
                    notice,
                    key: const ValueKey('accounting-export-notice'),
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
              ?tillSales?.files,
              for (final format in formats)
                AccountingFormatTile(
                  format: format,
                  below: format.kind == ExportKind.frEReporting ? tillSales?.salesReport : null,
                  refusal: refusals[format.id],
                  note: tillSales?.notes[format.id],
                  onFix: onFix,
                  onChosen: () => Navigator.of(context).pop(format),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// One format: its name, what the file claims, and, where it cannot be made,
/// why, with a button to the page that puts it right.
class AccountingFormatTile extends StatelessWidget {
  const AccountingFormatTile({
    super.key,
    required this.format,
    required this.onChosen,
    this.refusal,
    this.note,
    this.onFix,
    this.below,
  });

  final AccountingFormat format;

  /// Called when a format that can be made is tapped.
  final VoidCallback onChosen;
  final FormatRefusal? refusal;

  /// What the file would not hold, though it can be made.
  final String? note;

  /// What this file alone asks and leaves out, under its row: a field stands outside the row, which makes the file when tapped.
  final Widget? below;

  /// Opens the page that fixes [refusal].
  final ValueChanged<ExportFix>? onFix;

  /// Why the file cannot be made, and the way to the page that fixes it.
  List<Widget> _refused(AppLocalizations l10n, Color error) => [
    if (refusal case (:final why, :final fix)) ...[
      Text(why, key: ValueKey('accounting-export-why-${format.id}'), style: TextStyle(color: error)),
      if (fix != null && onFix != null)
        TextButton(
          key: ValueKey('accounting-export-fix-${format.id}'),
          onPressed: () => onFix!(fix),
          child: Text(fix.label(l10n)),
        ),
    ],
  ];

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: _withBelow(ListTile(
        key: ValueKey('accounting-export-${format.id}'),
        contentPadding: EdgeInsets.zero,
        leading: Icon(_icon),
        title: Text(accountingFormatName(l10n, format)),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            ..._refused(l10n, scheme.error),
            if (note case final note?)
              Text(note, key: ValueKey('accounting-export-note-${format.id}'), style: TextStyle(color: scheme.error)),
            Text(_claimText(l10n), style: Theme.of(context).textTheme.bodySmall),
            // The certification note is NOT folded into the claim line.
            // "This is Portugal's own format" and "this software is not
            // certified in Portugal" are both true, and an owner who
            // reads only the first has been misled by omission.
            if (capabilityOf(format)
                .obligations
                .contains(Obligation.completePostedBooks))
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  // #2379 — a file of the local book's postings is complete
                  // books when everything passes through the app; one
                  // rebuilt from documents never is.
                  safTFinancialFormats.contains(format.id)
                      ? l10n.exportLocalBookOnly
                      : l10n.exportNoCompleteBooks,
                  key: const ValueKey('accounting-export-incomplete-books'),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.error),
                ),
              ),
            if (format.uncertifiedSoftware)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xs),
                child: Text(
                  l10n.exportUncertifiedSoftware,
                  key: const ValueKey('accounting-export-uncertified'),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: scheme.error),
                ),
              ),
          ],
        ),
        enabled: refusal == null,
        onTap: refusal == null ? onChosen : null,
      )),
    );
  }

  /// [row] with [below] under it, in line with the words of the row.
  Widget _withBelow(Widget row) => switch (below) {
    null => row,
    final below => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        row,
        Padding(padding: const EdgeInsetsDirectional.only(start: AppSpacing.xl), child: below),
      ],
    ),
  };

  /// #4418 -- by the writer family the format declares, never by its id.
  IconData get _icon => switch (format.kind) {
        ExportKind.fec ||
        ExportKind.datev ||
        ExportKind.sage ||
        ExportKind.xeroInvoices ||
        ExportKind.swissKmu ||
        ExportKind.swissBanana ||
        ExportKind.bcJournal ||
        ExportKind.sage50CaJournal => Icons.table_chart_outlined,
        ExportKind.saft || ExportKind.saftPortugal || ExportKind.saftFinancial => Icons.code_outlined,
        ExportKind.auditTrail => Icons.fact_check_outlined,
        ExportKind.archiveBundle || ExportKind.gobd => Icons.archive_outlined,
        ExportKind.accountantCsv ||
        ExportKind.frEReporting ||
        ExportKind.bookReport ||
        ExportKind.genericJournal => Icons.description_outlined,
      };

  /// What the file claims. Deliberately blunt: this is the sentence that
  /// stops someone filing an accountant's working file as a tax return.
  String _claimText(AppLocalizations l10n) => switch (format.claim) {
        FormatClaim.regulatory => l10n.exportClaimRegulatory,
        FormatClaim.exchange => l10n.exportClaimExchange,
        FormatClaim.subset => l10n.exportClaimSubset,
      };
}

/// The name the person chose the format [formatId] by, for a log that keeps its id: [accountingFormatName] of the
/// registered format, and a plain word for one this app no longer offers, never the id.
String accountingFormatNameOf(AppLocalizations l10n, String formatId) => switch (exportFormatOf(formatId)) {
  final format? => accountingFormatName(l10n, format),
  null => l10n.accountingExportsFormatOther,
};

/// The name of [format] on screen: by its writer family (#4418); the SAF-T
/// Financial family names its country's file, and a format without words of
/// its own (a book report, a country not worded yet) reads as its id.
String accountingFormatName(AppLocalizations l10n, AccountingFormat format) => switch (format.kind) {
  ExportKind.fec => l10n.invoiceExportFec,
  ExportKind.saft => l10n.invoiceExportSafT,
  ExportKind.saftPortugal => l10n.invoiceExportSafTPt,
  ExportKind.saftFinancial => _saftFinancialName(l10n, format.id),
  ExportKind.datev => l10n.invoiceExportDatev,
  ExportKind.sage => l10n.invoiceExportSage,
  ExportKind.xeroInvoices => l10n.invoiceExportXeroInvoiceCsv,
  ExportKind.swissKmu => l10n.invoiceExportSwissKmu,
  ExportKind.swissBanana => l10n.invoiceExportBanana,
  ExportKind.bcJournal => l10n.invoiceExportBcJournal,
  ExportKind.sage50CaJournal => l10n.invoiceExportSage50Ca,
  ExportKind.accountantCsv => l10n.invoiceExportAccountantCsv,
  ExportKind.genericJournal => l10n.invoiceExportGenericJournal,
  ExportKind.auditTrail => l10n.invoiceExportAuditTrail,
  ExportKind.frEReporting => l10n.invoiceExportFrEReporting,
  ExportKind.archiveBundle => l10n.invoiceExportBundle,
  ExportKind.gobd => l10n.invoiceExportGobd,
  // #5002 -- a book report is named as the reports name it, never by its identifier
  ExportKind.bookReport => switch (BookReport.of(format.id)) {
    BookReport.generalLedger => l10n.reportDocGeneralLedger,
    BookReport.trialBalance => l10n.reportDocTrialBalance,
    BookReport.journals => l10n.reportDocJournals,
    null => format.id,
  },
};

String _saftFinancialName(AppLocalizations l10n, String id) => switch (SaftFinancialFile.of(id)) {
  SaftFinancialFile.norway => l10n.invoiceExportSafTNo,
  SaftFinancialFile.luxembourg => l10n.invoiceExportFaiaLu,
  SaftFinancialFile.austria => l10n.invoiceExportSafTAt,
  SaftFinancialFile.oecdFull => l10n.invoiceExportSafTFull,
  SaftFinancialFile.denmark => l10n.invoiceExportSafTDk,
  SaftFinancialFile.romania => l10n.invoiceExportSafTRo,
  SaftFinancialFile.unknown => id,
};
