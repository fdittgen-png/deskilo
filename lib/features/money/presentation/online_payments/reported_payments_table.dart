// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payments a provider reported something about, as a table at the desk and as cards on a phone.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../domain/reported_payment.dart';
import '../../providers/money_workspace_seam.dart';

/// The payments, the newest report first; a row opens the page of its payment.
class ReportedPaymentsTable extends ConsumerWidget {
  const ReportedPaymentsTable({required this.payments, required this.cardBuilder, super.key});

  final List<ReportedPayment> payments;

  /// A payment on a phone.
  final Widget Function(BuildContext context, ReportedPayment payment) cardBuilder;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final dates = format.dates(DateShape.date);
    final names = ref.watch(memberNamesProvider).settled ?? const <String, String>{}; // empty-ok: the names follow
    String nameOf(ReportedPayment p) => names[p.memberId] ?? '';
    return RecordsTable<ReportedPayment>(
      tableId: 'reported-payments',
      rows: payments,
      keyOf: (p) => p.id,
      searchText: (p) => '${p.reference} ${nameOf(p)}',
      onOpen: (p) => context.push(Routes.moneyOnlinePayment(p.id)),
      empty: Center(child: Text(l10n.payRecordListEmpty, key: const ValueKey('pay-record-list-empty'))),
      initialQuery: const RecordsQuery(sortColumn: 'reported', ascending: false),
      columns: [
        RecordColumn(
          id: 'reported',
          label: l10n.payRecordColReported,
          kind: RecordColumnKind.date,
          flex: 2,
          hideable: false,
          sortKey: _lastReportOf,
          cell: (_, p) => Text(dates.format(_lastReportOf(p))),
        ),
        RecordColumn(
          id: 'customer',
          label: l10n.invoicingColCustomer,
          rank: 0,
          flex: 3,
          sortKey: nameOf,
          cell: (_, p) => Text(nameOf(p), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'reference',
          label: l10n.dataReportColumnReference,
          rank: 3,
          flex: 3,
          staysBeside: false,
          cell: (_, p) => Text(p.reference, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'paid',
          label: l10n.payRecordColPaid,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 2,
          sortKey: (p) => p.paidCents,
          cell: (_, p) => Text(format.money(p.paidCents, currency: p.currency)),
        ),
        RecordColumn(
          id: 'left',
          label: l10n.payRecordColLeft,
          kind: RecordColumnKind.number,
          rank: 1,
          flex: 2,
          // an amount nobody reported leaves the rest unknown: said, never shown as a zero
          cell: (_, p) => Text(switch (p.remainder.leftCents) {
            null => l10n.payRecordLeftNotKnown,
            final left => format.money(left, currency: p.currency),
          }),
        ),
        RecordColumn(
          id: 'waiting',
          label: l10n.payRecordColWaiting,
          kind: RecordColumnKind.number,
          rank: 2,
          flex: 2,
          sortKey: (p) => p.waiting.length,
          cell: (_, p) => Text('${p.waiting.length}'),
        ),
      ],
      cardBuilder: cardBuilder,
    );
  }
}

/// The day of the newest report about [payment]; its own day while there is none.
DateTime _lastReportOf(ReportedPayment payment) => payment.records
    .map((r) => r.day ?? r.reportedAt)
    .fold(payment.createdAt, (a, b) => b.isAfter(a) ? b : a);
