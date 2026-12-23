// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The task that sells a carnet: every carnet offered stands with its price and how long it is valid, one is chosen, and
// the button names the amount before it is tapped.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/fact_line.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/i18n/money_format.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/read_task.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/kit/radio_row.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/credit_product.dart';
import '../../providers/credit_providers.dart';
import '../../providers/money_providers.dart';
import '../vat_price_label.dart';

/// Asks which carnet to sell; resolves with its id once the button with the amount is pressed, null when it is left.
Future<String?> showCarnetSale(BuildContext context, WidgetRef ref) async {
  final workspace = ref.read(currentWorkspaceProvider).value;
  if (workspace == null) return null;
  final chargesVat = chargesVatOf(workspace.vatRegime);
  return showReadTask<String>(
    context,
    size: TaskSize.standard,
    title: context.l10n.carnetSell,
    reads: [creditProductsProvider, if (chargesVat) vatRatesProvider],
    builder: (context, ref) => _CarnetChoice(
      products: [
        for (final p in ref.read(creditProductsProvider).requireValue)
          if (p.active) p,
      ],
      chargesVat: chargesVat,
      rates: chargesVat ? ref.read(vatRatesProvider).requireValue : const [],
      money: appFormatOf(context).moneyIn(workspace.currencyCode),
    ),
  );
}

/// The carnets offered, one to choose, and the button that sells it; it pops the id of the carnet.
class _CarnetChoice extends StatefulWidget {
  const _CarnetChoice({required this.products, required this.chargesVat, required this.rates, required this.money});

  final List<CreditProduct> products;
  final bool chargesVat;
  final List<VatRate> rates;
  final MoneyFormat money;

  @override
  State<_CarnetChoice> createState() => _CarnetChoiceState();
}

class _CarnetChoiceState extends State<_CarnetChoice> {
  CreditProduct? _chosen;

  /// One carnet: its half-days and its price, then its name and how long it is valid.
  Widget _row(BuildContext context, CreditProduct p) {
    final l10n = context.l10n;
    final price = grossPriceText(
      l10n,
      widget.money.formatMinor(p.priceCents),
      chargesVat: widget.chargesVat,
      rates: widget.rates,
      vatRateId: p.vatRateId,
      format: appFormatOf(context),
    );
    return RadioRow<String>(
      key: ValueKey('sell-carnet-${p.id}'),
      value: p.id,
      title: Text(l10n.carnetSummary(p.halfDays, price)),
      subtitle: Text(
        factLine(l10n, [
          p.name,
          if (p.validityMonths case final months?) l10n.carnetValidMonths(months) else l10n.carnetNeverEnds,
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (widget.products.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Text(l10n.carnetsNoneToSell(l10n.billingTitle), key: const ValueKey('carnets-none-to-sell')),
      );
    }
    final chosen = _chosen;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        RadioGroup<String>(
          groupValue: chosen?.id,
          onChanged: (id) => setState(() => _chosen = widget.products.where((p) => p.id == id).firstOrNull),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final p in widget.products) _row(context, p)],
          ),
        ),
        const SizedBox(height: AppSpacing.lg),
        FilledButton(
          key: const ValueKey('carnet-sell-submit'),
          onPressed: chosen == null ? null : () => Navigator.of(context).pop(chosen.id),
          child: Text(
            chosen == null ? l10n.carnetSellChoose : l10n.carnetSellFor(widget.money.formatMinor(chosen.priceCents)),
          ),
        ),
      ],
    );
  }
}
