// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3616 (desk M3) — a VAT return as a long task (#3608) at its address,
// `/vat-declarations/<id>`: the form's boxes on the left, as the
// jurisdiction package lays them out and names them; on the right the
// documents of the box chosen, "documents of this period at this rate",
// under one line that compares them with the box (the decision on #3616):
// equal, nothing more; different, both figures and the difference in
// words. Every amount is in the return's currency. A box made of purchases,
// a category or a correction lists no sum it cannot hold, and says so.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart'
    show Invoice, VatTaxPointAmount;
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/long_task_page.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/vat_return_documents.dart';
import '../../providers/credit_providers.dart';
import '../../providers/recorded_invoices.dart';
import '../../providers/till_sales_left_out_providers.dart';
import '../../providers/vat_declaration_providers.dart';
import '../vat_tax_point_labels.dart';
import '../widgets/order_payments_left_out_section.dart';
import '../widgets/till_in_return_section.dart';
import '../widgets/till_sales_left_out_section.dart';
import '../widgets/vat_left_out_section.dart';

/// The return [declarationId] at its address.
class VatReturnPage extends ConsumerStatefulWidget {
  const VatReturnPage({super.key, required this.declarationId});

  final String declarationId;

  @override
  ConsumerState<VatReturnPage> createState() => _VatReturnPageState();
}

class _VatReturnPageState extends ConsumerState<VatReturnPage> {
  /// The box whose documents are shown.
  final ValueNotifier<String?> _chosen = ValueNotifier(null);

  /// The days of [declaration], as the till is asked about them.
  TillReturnPeriod _till(VatDeclaration declaration) =>
      (workspaceId: ref.watch(invoicingBusinessProvider).id, from: declaration.periodStart, to: declaration.periodEnd);

  @override
  void dispose() {
    _chosen.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final read = ref.watch(vatReturnBoxesProvider(widget.declarationId));
    final found = read.value;
    final Widget body = switch (read) {
      AsyncError(:final error) => ReadFailureBanner(
        error: error,
        onRetry: () =>
            ref.invalidate(vatReturnBoxesProvider(widget.declarationId)),
      ),
      AsyncData(value: null) => Center(
        child: Text(
          l.searchRecordUnreadable,
          key: const ValueKey('vat-return-unreadable'),
        ),
      ),
      AsyncData(value: final r?) => _Boxes(
        leading: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TillSalesLeftOutSection(
              period: (
                workspaceId: ref.watch(invoicingBusinessProvider).id,
                from: r.declaration.periodStart,
                to: r.declaration.periodEnd,
                issuerSiteId: null,
              ),
            ),
            TillInReturnSection(period: _till(r.declaration), storedMinor: r.declaration.tillGrossCents),
            if (r.declaration.isFiled && r.declaration.tillLeftOut && ref.watch(ownsBusinessProvider))
              TillTakeInButton(
                declarationId: r.declaration.id,
                period: _till(r.declaration),
              ),
            VatLeftOutSection(
              workspaceId: ref.watch(invoicingBusinessProvider).id,
              start: r.declaration.periodStart,
              end: r.declaration.periodEnd,
            ),
            OrderPaymentsLeftOutSection(
              period: (
                workspaceId: ref.watch(invoicingBusinessProvider).id,
                from: r.declaration.periodStart,
                to: r.declaration.periodEnd,
              ),
            ),
            if (r.declaration.abroadNetCents != 0)
              Padding(
                padding: AppSpacing.mdAll,
                child: Text(vatAbroadNote(l, appFormatOf(context), r.declaration), key: const ValueKey('vat-return-abroad')),
              ),
          ],
        ),
        boxes: r.boxes,
        chosen: _chosen,
        currency: r.declaration.currency,
      ),
      _ => const LoadingView(),
    };
    final money = appFormatOf(context).moneyIn(found?.declaration.currency);
    return LongTaskPage(
      title: l.vatDeclTitle,
      fallbackAddress: '/vat-declarations',
      form: body,
      summary: found == null
          ? null
          : ValueListenableBuilder(
              valueListenable: _chosen,
              builder: (context, code, _) => _Documents(
                box: found.boxes.where((b) => b.box.code == code).firstOrNull,
                money: money,
              ),
            ),
    );
  }
}

/// The form's boxes; a tap shows a box's documents.
class _Boxes extends StatelessWidget {
  const _Boxes({
    required this.leading,
    required this.boxes,
    required this.chosen,
    required this.currency,
  });

  /// What stands above the boxes: the sales at the till, the bills and the payments on orders the return leaves out.
  final Widget leading;
  final List<VatBoxDocuments> boxes;
  final ValueNotifier<String?> chosen;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final money = appFormatOf(context).moneyIn(currency);
    final beside = LongTaskLayout.maybeOf(context)?.summaryBeside ?? true;
    return ValueListenableBuilder(
      valueListenable: chosen,
      builder: (context, code, _) => ListView(
        key: const ValueKey('vat-return-boxes'),
        padding: AppSpacing.mdAll,
        children: [
          leading,
          for (final b in boxes)
            ListTile(
              key: ValueKey('vat-return-box-${b.box.code}'),
              selected: b.box.code == code,
              title: Text(b.box.label),
              leading: Text(b.box.code),
              trailing: Text(money.formatMinor(b.declared)),
              onTap: () => chosen.value = b.box.code,
            ),
          // Below the expanded class the documents follow the boxes.
          if (!beside)
            _Documents(
              box: boxes.where((b) => b.box.code == code).firstOrNull,
              money: money,
            ),
        ],
      ),
    );
  }
}

/// The documents of [box], under the line comparing them with it.
class _Documents extends ConsumerWidget {
  const _Documents({required this.box, required this.money});

  final VatBoxDocuments? box;
  final MoneyFormat money;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final b = box;
    if (b == null) {
      return Padding(
        padding: AppSpacing.mdAll,
        child: Text(l.vatReturnChooseBox),
      );
    }
    final invoices = {
      for (final i
          in ref.watch(shownInvoicesProvider).value ??
              const <
                Invoice
              >[]) // empty-ok: a number is a label; an unread one is left blank
        i.id: i,
    };
    return Column(
      key: ValueKey('vat-return-documents-${b.box.code}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: AppSpacing.mdAll,
          child: Text(
            l.vatReturnDocumentsTitle,
            style: Theme.of(context).textTheme.titleSmall,
          ),
        ),
        // Equal says nothing more; a difference, or a box not added up
        // here, is said in one line.
        if (_comparison(l, b, money) case final line?)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(line, key: const ValueKey('vat-return-comparison')),
          ),
        if (b.today != null || b.holdsTill)
          for (final p in b.documents)
            _document(context, p, invoices[p.invoiceId]),
      ],
    );
  }

  Widget _document(BuildContext context, VatTaxPointAmount p, Invoice? i) =>
      ListTile(
        key: ValueKey('vat-return-document-${p.invoiceId}-${p.percent}'),
        title: Text(i?.number ?? ''),
        subtitle: Text(i?.memberName ?? ''),
        trailing: Text(money.formatMinor(p.netCents)),
      );

  /// The one line under a box: what its documents say against it.
  static String? _comparison(
    AppLocalizations l,
    VatBoxDocuments b,
    MoneyFormat money,
  ) {
    if (b.holdsTill) {
      final invoices = b.besideTill;
      if (invoices == null || invoices.today == invoices.declared) return l.vatReturnHoldsTill;
      final changed = l.vatReturnTillInvoicesDiffer(
        money.formatMinor(invoices.declared),
        money.formatMinor(invoices.today),
        money.formatMinor((invoices.today - invoices.declared).abs()),
        invoices.today > invoices.declared ? 'more' : 'less',
      );
      return '${l.vatReturnHoldsTill} $changed';
    }
    final difference = b.difference;
    if (difference == null) return l.vatReturnNotCompared;
    if (difference == 0) return null;
    return l.vatReturnDocumentsDiffer(
      money.formatMinor(b.declared),
      money.formatMinor(b.documented!),
      money.formatMinor(difference.abs()),
      difference > 0 ? 'more' : 'less',
    );
  }
}
