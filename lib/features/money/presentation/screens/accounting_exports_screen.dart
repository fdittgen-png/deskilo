// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3616 (desk M3) — the files handed to the accountant, as records (#3606):
// when, the period, the format, who made it, its rows and its fingerprint,
// and whether the period was closed (then the same file every time). The
// log keeps no file, so no row offers a Download (the decision on #3616):
// "Export again" makes a NEW export of that period, with its own entry in
// this log, and "New export" one of every invoice, as the register does.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show BookExport;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/calendar_days.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../application/generic_journal_export.dart';
import '../../domain/misstated_exports.dart';
import '../../providers/book_period_providers.dart';
import '../../providers/book_profile_providers.dart';
import '../../providers/money_providers.dart';
import '../accounting_export.dart';
import '../widgets/accounting_export_sheet.dart' show accountingFormatNameOf;

/// `/money/accounting/exports`.
class AccountingExportsScreen extends ConsumerWidget {
  const AccountingExportsScreen({super.key});

  /// The invoices a file of [from]–[to] holds: those issued in it, never
  /// the voided ones, as the register's export takes them.
  static List<Invoice> _issuedIn(
    List<Invoice> invoices,
    DateTime from,
    DateTime to,
  ) => [
    for (final i in invoices)
      if (!i.isVoided && i.issuedWithin(from, addCalendarDays(to, 1))) i,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final workspaceId = ref.watch(invoicingBusinessProvider).id;
    final read = workspaceId.isEmpty
        ? null
        : ref.watch(bookPeriodsProvider(workspaceId));
    final invoices = ref.watch(shownInvoicesProvider);
    final names = ref.watch(memberLabelsProvider);
    final format = appFormatOf(context);
    final dates = format.dates(DateShape.date);
    String formatOf(BookExport e) => accountingFormatNameOf(l, e.formatId);
    String period(BookExport e) =>
        '${dates.format(e.from)} – ${dates.format(e.to)}';
    Future<void> again(BookExport e) => exportAccountingFile(
      context,
      ref,
      _issuedIn(invoices.requireValue, e.from, e.to),
      label: period(e),
      days: (window: (from: e.from, to: e.to), reportMonth: null),
    );
    return Scaffold(
      appBar: pageBar(context,
        title: l.accountingExportsTitle,
        actions: [
          OutlinedButton.icon(
            key: const ValueKey('accounting-exports-new'),
            onPressed: invoices.hasValue
                ? () => exportAccountingFile(context, ref, [
                    for (final i in invoices.requireValue)
                      if (!i.isVoided) i,
                  ], label: l.invoiceRegisterAllYears)
                : null,
            icon: const Icon(Icons.file_download_outlined),
            label: Text(l.invoiceAccountingExport),
          ),
        ],
      ),
      body: _WithWrongFiles(
        exports: read?.value?.exports ?? const <BookExport>[], // empty-ok: the table below shows loading or failed
        issuedIn: (e) => _issuedIn(invoices.value ?? const [], e.from, e.to), // empty-ok: named when the invoices are read
        nameOf: (e) => '${period(e)} (${formatOf(e)}, ${dates.format(e.exportedAt)})',
        child: RecordsTable<BookExport>(
          tableId: 'accounting-exports',
          rows: read?.value?.exports ?? const <BookExport>[], // empty-ok: the table shows loading or failed while it is not read
          state: switch (read) {
            AsyncData() => RecordsState.ready,
            AsyncError() => RecordsState.failed,
            _ => RecordsState.loading,
          },
          error: read?.error,
          onRetry: workspaceId.isEmpty
              ? null
              : () => ref.invalidate(bookPeriodsProvider(workspaceId)),
          keyOf: (e) => e.id,
          // the same period may have been exported again: the day tells the files apart
          nameOf: (e) => '${period(e)}, ${formatOf(e)}, ${dates.format(e.exportedAt)}',
          searchText: formatOf,
          onOpen: (_) {},
          empty: Center(child: Text(l.bookPeriodsNoExports)),
          initialQuery: const RecordsQuery(sortColumn: 'when', ascending: false),
          columns: [
            RecordColumn(
              id: 'when',
              label: l.numberSequenceDatePart,
              kind: RecordColumnKind.date,
              rank: 1,
              flex: 2,
              sortKey: (e) => e.exportedAt,
              cell: (_, e) => Text(dates.format(e.exportedAt)),
            ),
            RecordColumn(
              id: 'period',
              label: l.vatDeclPeriod,
              kind: RecordColumnKind.date,
              flex: 3,
              hideable: false,
              sortKey: (e) => e.from,
              cell: (_, e) => Text(period(e)),
            ),
            RecordColumn(
              id: 'format',
              label: l.taxRefFormat,
              rank: 2,
              flex: 2,
              sortKey: formatOf,
              cell: (_, e) => Text(formatOf(e)),
            ),
            RecordColumn(
              id: 'who',
              label: l.accountingExportsBy,
              rank: 0,
              flex: 3,
              cell: (_, e) => Text(
                names[e.exportedByMemberId] ?? '',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            RecordColumn(
              id: 'rows',
              label: l.accountingExportsRows,
              kind: RecordColumnKind.number,
              rank: 3,
              flex: 2,
              sortKey: (e) => e.rowCount,
              cell: (_, e) => Text(format.number(e.rowCount)),
            ),
            RecordColumn(
              id: 'fingerprint',
              label: l.accountingExportsFingerprint,
              kind: RecordColumnKind.documentNumber,
              rank: 4,
              flex: 3,
              // The first characters of the file's sha256: what the log
              // proves, and what a file of a closed period repeats.
              cell: (_, e) => Tooltip(
                message: e.closedPeriod ? l.bookPeriodsExportClosed : e.sha256,
                child: Text(
                  e.sha256.length > _fingerprintShown
                      ? e.sha256.substring(0, _fingerprintShown)
                      : e.sha256,
                  style: const TextStyle(
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
          ],
          rowActions: (e) => [
            RecordAction(
              id: 'again',
              label: l.accountingExportsAgain,
              icon: Icons.replay,
              unavailable: invoices.hasValue ? null : l.accountingStatusNotRead,
              onRun: again,
            ),
          ],
          cardBuilder: (context, e) => ListTile(
            title: Text(period(e)),
            subtitle: Text(formatOf(e)),
            trailing: Text(dates.format(e.exportedAt)),
          ),
        ),
      ),
    );
  }
}

/// The table under the files of the past that state an invoice wrongly (#5850), so that the accountant can be told.
class _WithWrongFiles extends ConsumerWidget {
  const _WithWrongFiles({
    required this.exports,
    required this.issuedIn,
    required this.nameOf,
    required this.child,
  });

  final List<BookExport> exports;
  final List<Invoice> Function(BookExport export) issuedIn;
  final String Function(BookExport export) nameOf;
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final books = ref.watch(bookProfilesProvider);
    final profiles = books.settled ?? const []; // empty-ok: a book that could not be read hides nothing
    final wrong = [
      // nothing is said before the books have answered: a file written from a local book is right
      if (!books.isLoading)
        ...misstatedExports(
          exports,
          issuedIn: issuedIn,
          keepsBook: (year) => localBookOf(profiles, year) != null,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wrong.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(left: AppSpacing.lg, top: AppSpacing.sm, right: AppSpacing.lg),
            child: InlineBanner(
              key: const ValueKey('accounting-exports-wrong'),
              icon: Icons.report_outlined,
              text: context.l10n.accountingExportsWrong(
                appFormatOf(context).dates(DateShape.date).format(exportsRightSince),
                wrong.map(nameOf).join(' · '),
              ),
            ),
          ),
        Expanded(child: child),
      ],
    );
  }
}

/// How many characters of a file's fingerprint the table shows.
const int _fingerprintShown = 8;
