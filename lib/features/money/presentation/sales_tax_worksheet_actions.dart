// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2362 -- the sales-tax worksheet of a period as a CSV file: the figures the
// owner of a US seller keys into each state's portal. The app files nothing.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../l10n/app_localizations.dart';
import '../providers/sales_tax_providers.dart';
import '../providers/till_sales_left_out_providers.dart';
import 'invoice_actions.dart';
import 'widgets/till_sales_left_out_section.dart';

/// What a return leaves out of the till in [period]. The sales tax return is made from the invoices alone, so in sales-tax
/// mode every sale and correction is named, with the reason; any other return names only what it does not hold.
class ReturnTillLeftOut extends ConsumerWidget {
  const ReturnTillLeftOut({required this.period, super.key});

  final TillSalesPeriod period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final salesTax = salesTaxModeOn(ref);
    return TillSalesLeftOutSection(
      period: period,
      documents: salesTax,
      reason: salesTax ? context.l10n.salesTaxTillReason : null,
    );
  }
}

/// What the worksheet says under its figures about the till's sales in [period], as [reader] counts them: nothing where there
/// are none, and that they could not be counted where that failed, so that the file never looks complete.
Future<List<String>> _tillNotes(
  TillSalesLeftOutReader reader,
  TillSalesPeriod period,
  AppLocalizations l10n,
  AppFormat format,
) async {
  try {
    final left = await reader.read(period);
    if (left.isEmpty) return const [];
    return [...tillSalesLeftOutSentences(l10n, left, format.moneyIn), l10n.salesTaxTillReason];
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the till was not counted for the sales tax return', error: e, stackTrace: st);
    return [l10n.tillSalesLeftOutUnread];
  }
}

/// The button beside the VAT report ones; nothing outside sales-tax mode.
class SalesTaxWorksheetButton extends ConsumerWidget {
  const SalesTaxWorksheetButton({
    super.key,
    required this.start,
    required this.end,
  });

  final DateTime start;
  final DateTime end;

  /// Saves the worksheet of `[start, end]` with what it leaves out of the till, or says there is nothing to state.
  Future<void> _save(
    BuildContext context,
    WidgetRef ref,
    ({String id, String currency}) workspace,
  ) async {
    final l10n = context.l10n;
    final commands = ref.read(salesTaxCommandsProvider);
    final notes = await _tillNotes(
      ref.read(tillSalesNotInDocumentsReaderProvider),
      (workspaceId: workspace.id, from: start, to: end, issuerSiteId: null),
      l10n,
      appFormatOf(context),
    );
    final csv = await commands.worksheetCsv(
      workspaceId: workspace.id,
      currency: workspace.currency,
      start: start,
      end: end,
      notes: notes,
    );
    if (!context.mounted) return;
    if (csv == null) {
      AppSnack.info(context, [l10n.salesTaxWorksheetEmpty, ...notes].join(' '));
      return;
    }
    await savePdfToDownloads(
      context,
      ref,
      bytes: Uint8List.fromList(utf8.encode(csv)),
      fileName: 'sales-tax-worksheet-${isoDay(start)}.csv',
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = salesTaxWorkspace(ref);
    if (workspace == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          key: const ValueKey('sales-tax-worksheet-csv'),
          onPressed: () => _save(context, ref, workspace),
          icon: const Icon(Icons.table_view_outlined),
          label: Text(context.l10n.salesTaxWorksheetCsv),
        ),
      ),
    );
  }
}
