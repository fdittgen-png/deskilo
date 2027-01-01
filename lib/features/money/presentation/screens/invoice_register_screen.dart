// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/files/file_delivery.dart';
import '../../../../core/files/file_delivery_notice.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/accounting_view.dart';
import '../../domain/export_reach.dart' show ExportWindow;
import '../../domain/register_csv.dart';
import '../../domain/register_period.dart';
import '../../providers/money_providers.dart';
import '../accounting_export.dart';
import '../invoice_actions.dart' show workspaceIsEu;
import '../invoice_status.dart';
import '../period_label.dart';
import '../widgets/invoice_detail_sheet.dart';
import '../widgets/invoice_integrity_check.dart';
import '../widgets/invoice_register_rows.dart';

/// The REGISTER: every invoice on one line — number, date, name, amount,
/// status — sorted by date, newest or oldest first (#4858: the number first).
///
/// The archive is a browsing surface (cards, filters, per-row actions);
/// this is the ledger view an accountant or a member scanning "what have I
/// been invoiced, what is settled" actually wants. The **name** column
/// follows the reader: an issuer scans MEMBERS, a member scans their own
/// invoice numbers — showing someone their own name in every row tells
/// them nothing.
///
/// A member sees only what concerns them: issued and not tagged erroneous
/// (RLS already scopes the rows to their own).
class InvoiceRegisterScreen extends ConsumerStatefulWidget {
  const InvoiceRegisterScreen({super.key, this.from, this.to});

  /// #2578 — the days a drill-through narrows the register to (`YYYY-MM`
  /// or `YYYY-MM-DD`); anything missing or malformed shows every invoice.
  final String? from;
  final String? to;

  @override
  ConsumerState<InvoiceRegisterScreen> createState() =>
      _InvoiceRegisterScreenState();
}

class _InvoiceRegisterScreenState
    extends ConsumerState<InvoiceRegisterScreen> {
  /// The window the register was opened on; cleared by the chip.
  late RegisterPeriod? _period = RegisterPeriod.parse(widget.from, widget.to);

  @override
  void didUpdateWidget(InvoiceRegisterScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The same route reopened with another window (a drill from a figure).
    if (oldWidget.from != widget.from || oldWidget.to != widget.to) {
      _period = RegisterPeriod.parse(widget.from, widget.to);
    }
  }

  /// null = every year. An accountant works a fiscal year at a time, and
  /// the SAF-T export takes exactly what the register shows.
  int? _year;

  /// An export is running: the one command the register owns.
  bool _exporting = false;

  /// The days the year in the bar and the window narrow the register to; null shows everything.
  ExportWindow? get _narrowed {
    final (year, period) = (_year, _period);
    if (year == null) return period == null ? null : (from: period.first, to: period.last);
    final (first, last) = (DateTime(year), DateTime(year, 12, 31));
    if (period == null) return (from: first, to: last);
    return (
      from: period.first.isAfter(first) ? period.first : first,
      to: period.last.isBefore(last) ? period.last : last,
    );
  }

  Future<void> _export(List<Invoice> shown, {required String label}) async {
    setState(() => _exporting = true);
    try {
      await exportAccountingFile(context, ref, shown, label: label, days: (window: _narrowed, reportMonth: null));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final invoicesAsync = ref.watch(shownInvoicesProvider);
    final matchesAsync = ref.watch(invoiceMatchesProvider);
    final remindersAsync = ref.watch(invoiceRemindersProvider);
    // #3680 — a row's status reads the matches and reminders: the table is
    // drawn only when they answered (an unread match is not "open").
    final statuses = ReadsAnswer.of([matchesAsync, remindersAsync]);
    final rawMatches = matchesAsync.value ?? const {}; // empty-ok: the table waits for `statuses`
    // #831 — a regrouped invoice reads paid through its settlement; the
    // settlement row keeps its own status.
    final matches = {
      ...rawMatches,
      ...accountingView(
              invoicesAsync.value ?? const [], rawMatches) // empty-ok: the table waits for the invoices (AsyncReadBody)
          .matches,
    };
    final reminders = remindersAsync.value ?? const {}; // empty-ok: the table waits for `statuses`
    final me = ref.watch(myMemberProvider).value;
    final permissions = ref.watch(myPermissionsProvider);
    // #2137 — the matrix decides, as on the invoices screen; it already
    // folds the legacy adminInvoicing grant in.
    final canIssue =
        me != null && permissions.contains(WorkspacePermission.issueInvoices);
    final showMemberNames = (me?.canAdminister ?? false) ||
        permissions.contains(WorkspacePermission.viewFinances);
    // #2365 — the accountant: reads the finances and exports, issues nothing.
    final canExport = permissions.contains(WorkspacePermission.exportData) &&
        (canIssue || permissions.contains(WorkspacePermission.viewFinances));
    // #4858 — a date as the invoice sheet says it, in the interface language.
    final dateFormat = appFormatOf(context).dates(DateShape.date);

    return Scaffold(
      appBar: pageBar(context,
        title: l10n.invoiceRegisterTitle,
        actions: [
          // #3614 — the year in the bar, beside the export.
          if (invoicesAsync.value case final invoices?)
            if (_yearsOf(invoices) case final years when years.length > 1)
              _yearPicker(l10n, years),
          // #1310 S0 — an accounting export (and the archive bundle
          // behind it) is a bulk export: exportData governs it, beside
          // the issuing right that decides whose invoices are visible.
          if (canExport)
            IconButton(
              key: const ValueKey('invoice-accounting-export'),
              // Named for the ACTION, not for one of the seven formats
              // behind it (#669). It said "(SAF-T)" until an owner
              // hunting for the accounting export walked past it.
              tooltip: l10n.invoiceAccountingExport,
              icon: const Icon(Icons.plagiarism_outlined),
              // #3061 — one export at a time: the button is off from the
              // tap until the run ends, however it ends.
              // #3680 — nothing to export before the invoices answered.
              onPressed: _exporting || !invoicesAsync.hasValue
                  ? null
                  : () => _export(
                      _visible(invoicesAsync.requireValue, canIssue || canExport),
                      label: _year?.toString() ??
                          (_period == null
                              ? l10n.invoiceRegisterAllYears
                              : _periodText(l10n, dateFormat, _period!)),
                    ),
            ),
        ],
      ),
      body: Column(children: [
        if (_period case final period?)
          _periodChip(l10n, dateFormat, period),
        Expanded(
          child: AsyncReadBody<List<Invoice>>(
            value: invoicesAsync,
            onRetry: () => ref.invalidate(invoicesProvider),
            data: (invoices) =>
                statuses.standIn(
                  onRetry: () => ref
                    ..invalidate(invoiceMatchesProvider)
                    ..invalidate(invoiceRemindersProvider),
                ) ??
                InvoiceIntegrityCheck(
                  invoiceIds: [for (final i in _shown(invoices, canIssue)) i.id],
                  builder: (context, integrity, unverified) => _table(
                    context,
                    above: integrity,
                    invoices: _shown(invoices, canIssue),
                    view: (
                      all: invoices,
                      matches: matches,
                      reminders: reminders,
                      dateFormat: dateFormat,
                      showMemberNames: showMemberNames,
                      canIssue: canIssue,
                      canExport: canExport,
                      unverified: unverified,
                    ),
                  ),
                ),
          ),
        ),
      ]),
    );
  }

  String _periodText(
    AppLocalizations l10n,
    DateFormat dateFormat,
    RegisterPeriod period,
  ) => l10n.invoiceRegisterPeriod(
    dateFormat.format(period.first),
    dateFormat.format(period.last),
  );

  /// #2578 — says which days the rows are, and takes the narrowing off.
  Widget _periodChip(
    AppLocalizations l10n,
    DateFormat dateFormat,
    RegisterPeriod period,
  ) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.lg,
        top: AppSpacing.md,
        right: AppSpacing.lg,
      ),
      child: InputChip(
        key: const ValueKey('invoice-register-period'),
        label: Text(_periodText(l10n, dateFormat, period)),
        deleteIcon: const Icon(Icons.close, key: ValueKey('invoice-register-period-clear')),
        deleteButtonTooltipMessage: l10n.invoiceRegisterPeriodClear,
        onDeleted: () => setState(() => _period = null),
      ),
    ),
  );

  /// What the table shows of [invoices]: opened on months, as a figure does,
  /// the invoices that make the figure of these months, whose sum it is.
  /// The accounting export goes by the day of issue instead ([_visible]).
  List<Invoice> _shown(List<Invoice> invoices, bool canIssue) => switch (_period) {
    final period? when period.wholeMonths => [
      for (final i in period.listed(invoices))
        if (_year == null || i.issuedAt.year == _year) i,
    ],
    _ => _visible(invoices, canIssue),
  };

  /// What this reader may see, narrowed to the picked year. Erroneous
  /// documents stay with the people who correct them; a member's register
  /// only carries what they owe or have paid.
  List<Invoice> _visible(List<Invoice> invoices, bool canIssue) => [
        for (final invoice in invoices)
          if ((canIssue || !invoice.isVoided) &&
              (_year == null || invoice.issuedAt.year == _year) &&
              (_period?.contains(invoice.issuedAt) ?? true))
            invoice,
      ];

  Widget _table(
    BuildContext context, {
    required Widget above,
    required List<Invoice> invoices,
    required InvoiceRegisterView view,
  }) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    void open(Invoice i) => _open(
      i,
      match: view.matches[i.id],
      reminder: view.reminders[i.id],
      canIssue: view.canIssue,
      showMemberName: view.showMemberNames,
    );
    // #3606 — the register is a records table: sorted, filtered, selected;
    // one total per currency, never one sum across them.
    return RecordsTable<Invoice>(
          tableId: 'invoice-register',
          above: invoices.isEmpty ? null : above,
          rows: invoices,
          keyOf: (i) => i.id,
          initialQuery: const RecordsQuery(
            sortColumn: 'date',
            ascending: false,
          ),
          searchText: (i) =>
              '${i.memberName} ${i.number} ${invoicePeriodLabel(context, i)}',
          onOpen: open,
          empty: EmptyState(
            icon: Icons.receipt_long_outlined,
            title: l10n.invoicesEmpty,
          ),
          amountOf: (i) => (currency: i.currency, minor: i.totalCents),
          formatAmount: (c, m) => format.moneyIn(c).formatMinor(m),
          columns: invoiceRegisterColumns(context, view),
          // #3614 — the statuses as chips, with their counts.
          chips: [
            for (final status in InvoiceLifecycle.values)
              RecordChip(
                id: status.name,
                label: invoiceLifecycleLabel(l10n, status),
                keeps: (i) =>
                    invoiceLifecycleOf(i, view.matches[i.id], all: view.all, matches: view.matches) == status,
              ),
          ],
          bulkActions: [
            // #3606 — the selection as a CSV of the register's columns,
            // behind the register's export permission. Not an accounting
            // file: the year's audit export stays whole, on the app bar.
            if (view.canExport)
              RecordBulkAction(
                id: 'download',
                label: l10n.invoiceRegisterDownloadSelected,
                icon: Icons.file_download_outlined,
                onRun: (keys) => _download(
                  context,
                  [
                    for (final i in invoices)
                      if (keys.contains(i.id)) i,
                  ],
                  all: view.all,
                  matches: view.matches,
                ),
              ),
          ],
          cardBuilder: (context, i) => invoiceRegisterCard(context, i, view),
        );
  }

  /// The years the register spans, the latest first.
  static List<int> _yearsOf(List<Invoice> invoices) =>
      {for (final i in invoices) i.issuedAt.year}.toList()
        ..sort((a, b) => b.compareTo(a));

  /// The year's narrowing, when the register spans more than one.
  Widget _yearPicker(AppLocalizations l10n, List<int> years) => Padding(
    padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
    child: AppCompactDropdown<int?>(
      key: const ValueKey('invoice-register-year'),
      value: _year,
      semanticLabel: l10n.numberSequenceDateYear,
      items: [
        (null, l10n.invoiceRegisterAllYears),
        // A year is a number, not copy: the digits go through a variable.
        for (final year in years) (year, year.toString()),
      ],
      onChanged: (value) => setState(() => _year = value),
    ),
  );

  /// #3606 — [selected] as the register's CSV, through the platform's
  /// file delivery.
  Future<void> _download(
    BuildContext context,
    List<Invoice> selected, {
    required List<Invoice> all,
    required Map<String, InvoiceMatch> matches,
  }) async {
    final l10n = context.l10n;
    final bytes = registerCsv(
      selected,
      header: (
        date: l10n.numberSequenceDatePart,
        number: l10n.invoiceRegisterNumber,
        member: l10n.invoiceRegisterMember,
        period: l10n.invoiceRegisterPeriodColumn,
        amount: l10n.invoiceRegisterAmount,
        currency: l10n.invoiceRegisterCurrency,
        status: l10n.invoiceRegisterStatus,
      ),
      period: (i) => invoiceMonth(context, i) ?? '',
      status: (i) =>
          invoiceLifecycleLabel(l10n, invoiceLifecycleOf(i, matches[i.id], all: all, matches: matches)),
    );
    final name = registerCsvName(
      ref.read(currentWorkspaceProvider).value?.name ?? '',
      ref.read(clockProvider).now(),
    );
    Future<void> deliver() async {
      final delivery = await deliverFile(
        context,
        ref,
        bytes: bytes,
        fileName: name,
      );
      if (!context.mounted) return;
      announceFileDelivery(context, delivery, retry: deliver);
    }

    await deliver();
  }

  Future<void> _open(
    Invoice invoice, {
    required InvoiceMatch? match,
    required ({int count, DateTime last})? reminder,
    required bool canIssue,
    required bool showMemberName,
  }) async {
    final countryCode =
        ref.read(currentWorkspaceProvider).value?.countryCode ?? '';
    await showInvoiceDetailSheet(
      context,
      ref: ref,
      view: InvoiceDetailView(
        invoice: invoice,
        match: match,
        canIssue: canIssue,
        isEu: workspaceIsEu(ref, countryCode),
        reminder: reminder,
        showMemberName: showMemberName,
        transmission: ref.read(invoiceTransmissionsProvider).value?[invoice.id],
      ),
    );
  }
}
