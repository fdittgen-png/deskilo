// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4858 — the invoice register's rows: its columns at the desk and its card on
// a phone. The number comes first, as on every invoice; Period holds the month
// an invoice covers and nothing else; a date reads as the invoice sheet says
// it; a status is never cut; and the card carries the number and the
// integrity mark the desk row shows.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show DocumentNumber;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/window_class.dart';
import '../../../../core/ui/kit/records_table_model.dart';
import '../../../../core/ui/kit/two_line_row.dart';
import '../invoice_status.dart';
import '../period_label.dart';
import 'invoice_integrity_chip.dart';
import 'invoice_remaining_column.dart';

/// What the register's table reads beside the invoices.
typedef InvoiceRegisterView = ({
  List<Invoice> all,
  Map<String, InvoiceMatch> matches,
  Map<String, ({int count, DateTime last})> reminders,
  DateFormat dateFormat,
  bool showMemberNames,
  bool canIssue,
  bool canExport,
});

/// The name that means something to THIS reader: an issuer scans members, a
/// member scans their own invoice numbers.
String _nameOf(Invoice i, InvoiceRegisterView view) =>
    view.showMemberNames ? i.memberName : i.number;

/// The register's columns: the number first; the member's name only for a
/// reader who scans people (a member's own register would repeat the number).
List<RecordColumn<Invoice>> invoiceRegisterColumns(
  BuildContext context,
  InvoiceRegisterView view,
) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final muted = Theme.of(context).colorScheme.onSurfaceVariant;
  final longestNumber = view.all.fold(
    '',
    (widest, i) => i.number.length > widest.length ? i.number : widest,
  );
  return [
    RecordColumn(
      id: 'number',
      label: l10n.invoiceRegisterNumber,
      flex: 2,
      hideable: false,
      sortKey: (i) => DocumentNumber(i.number),
      sample: longestNumber.isEmpty ? null : longestNumber, // read whole
      cell: (_, i) => Text(i.number, key: ValueKey('invoice-number-${i.id}')),
    ),
    RecordColumn(
      id: 'date',
      label: l10n.numberSequenceDatePart,
      flex: 2,
      sortKey: (i) => i.issuedAt,
      sample: view.dateFormat.format(DateTime(2026, 12, 28)), // read whole
      cell: (_, i) => Text(view.dateFormat.format(i.issuedAt)),
    ),
    if (view.showMemberNames)
      RecordColumn(
        id: 'name',
        label: l10n.invoiceRegisterName,
        flex: 3,
        hideable: false,
        sortKey: (i) => i.memberName,
        cell: (_, i) => Text(i.memberName, overflow: TextOverflow.ellipsis),
      ),
    RecordColumn(
      id: 'period',
      label: l10n.invoiceRegisterPeriodColumn,
      flex: 2,
      // Below a desk the number, date, amount and status keep the room.
      shownFrom: WindowClass.expanded,
      cell: (context, i) => Text(
        invoiceMonth(context, i) ?? '',
        overflow: TextOverflow.ellipsis,
        style: TextStyle(color: muted),
      ),
    ),
    RecordColumn(
      id: 'amount',
      label: l10n.invoiceRegisterAmount,
      numeric: true,
      flex: 2,
      sortKey: (i) => i.totalCents,
      cell: (_, i) =>
          Text(format.moneyIn(i.currency).formatMinor(i.totalCents)),
    ),
    invoiceRemainingColumn(context, all: view.all, matches: view.matches),
    RecordColumn(
      id: 'status',
      label: l10n.invoiceRegisterStatus,
      flex: 3,
      // What the register is scanned for: never the column that gives way.
      hideable: false,
      cell: (_, i) => invoiceStatusChip(
        context,
        invoiceLifecycleOf(i, view.matches[i.id], all: view.all, matches: view.matches),
        whole: true,
      ),
    ),
    // #956 — the fingerprint, checked on demand.
    RecordColumn(
      id: 'integrity',
      label: l10n.invoiceRegisterIntegrity,
      flex: 3,
      shownFrom: WindowClass.expanded,
      cell: (_, i) => InvoiceIntegrityChip(invoiceId: i.id),
    ),
  ];
}

/// An invoice as a card, on a phone: who, the number and the date (and the
/// month it covers), the amount, then its status and its integrity mark.
Widget invoiceRegisterCard(
  BuildContext context,
  Invoice i,
  InvoiceRegisterView view,
) {
  final month = invoiceMonth(context, i);
  final caption = [
    if (view.showMemberNames) i.number,
    view.dateFormat.format(i.issuedAt),
    ?month,
  ].join(' · ');
  return Card(
    child: TwoLineRow(
      title: _nameOf(i, view),
      caption: Text(caption),
      amount: appFormatOf(context).moneyIn(i.currency).formatMinor(i.totalCents),
      onTap: null, // the table's card opens the invoice
      trailing: Wrap(
        alignment: WrapAlignment.end,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.xs,
        children: [
          InvoiceIntegrityChip(invoiceId: i.id),
          invoiceStatusChip(
            context,
            invoiceLifecycleOf(i, view.matches[i.id], all: view.all, matches: view.matches),
            whole: true,
          ),
        ],
      ),
    ),
  );
}
