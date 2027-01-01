// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the kinds of delivery charge: freight, packing, handling. Whoever may read them sees the list; whoever may
// change the settings makes and changes them. None is deleted: one no longer wanted is switched off.
import 'dart:async';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/ui/kit/master_list_page.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/charge_code.dart';
import '../../providers/charge_code_providers.dart';
import '../../providers/money_providers.dart' show vatRatesProvider;
import '../widgets/charge_code_sheet.dart';
import 'money_view_data.dart';

/// The page of the delivery charges.
class ChargeCodesScreen extends ConsumerWidget {
  const ChargeCodesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = MoneyViewData.gates(ref).workspace;
    final canChange = MoneyViewData.mayChangeSettings(ref);
    return MasterListPage(
      title: l10n.documentChargesTitle,
      intro: l10n.chargeCodesSubtitle,
      create: canChange
          ? ListNew(
              key: const ValueKey('charge-code-add'),
              label: l10n.chargeCodeAdd,
              onPressed: workspace == null ? null : () => showChargeCodeSheet(context, workspaceId: workspace.id),
            )
          : null,
      actions: [HelpDot(l10n.documentChargesTitle, anchor: MoneyHelpAnchor.moneyDeliveryCharges)],
      table: workspace == null ? const LoadingView() : _ChargeCodesTable(workspaceId: workspace.id, canChange: canChange),
    );
  }
}

/// The charges as a table, cards on a phone; one opens in its sheet for whoever may change it ([canChange]).
class _ChargeCodesTable extends ConsumerWidget {
  const _ChargeCodesTable({required this.workspaceId, required this.canChange});

  final String workspaceId;
  final bool canChange;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final read = ref.watch(chargeCodesProvider(workspaceId));
    final rates = ref.watch(vatRatesProvider).settled ?? const <VatRate>[]; // empty-ok: a rate not read is not named
    String amountText(int? minor) => minor == null ? '' : format.money(minor, currency: format.currencyCode);
    String state(ChargeCode c) => c.active ? '' : l10n.chargeCodeOff;
    String vat(ChargeCode c) {
      if (c.vatRateId == null) return l10n.documentChargeVatFollows;
      final rate = rates.where((r) => r.id == c.vatRateId).firstOrNull;
      return rate == null ? l10n.chargeCodeVatOwn : l10n.documentChargeVatOwn(format.ratePercent(rate.percent));
    }

    return RecordsTable<ChargeCode>(
      tableId: 'charge-codes',
      rows: read.value ?? const [], // empty-ok: a failed read is shown by [state] below, never as an empty list
      state: read.recordsState,
      error: read.error,
      onRetry: () => ref.invalidate(chargeCodesProvider(workspaceId)),
      keyOf: (c) => c.code,
      nameOf: (c) => c.label,
      searchText: (c) => '${c.code} ${c.label}',
      onOpen: (c) {
        if (canChange) unawaited(showChargeCodeSheet(context, workspaceId: workspaceId, code: c));
      },
      empty: Center(child: Text(l10n.chargeCodesEmpty, key: const ValueKey('charge-codes-none'))),
      columns: [
        RecordColumn(
          id: 'code',
          label: l10n.chargeCodeCode,
          flex: 2,
          hideable: false,
          sortKey: (c) => c.code,
          cell: (_, c) => Text(c.code, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'name',
          label: l10n.chargeCodeName,
          flex: 4,
          hideable: false,
          sortKey: (c) => c.label,
          cell: (_, c) => Text(c.label, key: ValueKey('charge-code-open-${c.code}'), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(id: 'vat', label: l10n.chargeCodeVat, rank: 2, flex: 3, cell: (_, c) => Text(vat(c))),
        RecordColumn(id: 'amount', label: l10n.documentChargeAmount, kind: RecordColumnKind.number, rank: 0, flex: 2, cell: (_, c) => Text(amountText(c.amountMinor))),
        RecordColumn(id: 'auto', label: l10n.chargeCodeAuto, rank: 1, flex: 2, cell: (_, c) => Text(c.auto ? l10n.chargeCodeAuto : '')),
        RecordColumn(id: 'state', label: l10n.masterListState, kind: RecordColumnKind.state, rank: 0, flex: 2, cell: (_, c) => Text(state(c))),
      ],
      cardBuilder: (context, c) => RecordCard<ChargeCode>(
        key: ValueKey('charge-code-open-${c.code}'),
        row: c,
        title: c.label,
        subtitle: [c.code, if (c.amountMinor != null) amountText(c.amountMinor), vat(c), if (!c.active) state(c)].join(' · '),
        keyOf: (a) => ValueKey('charge-code-${a.id}-${c.code}'),
      ),
    );
  }
}
