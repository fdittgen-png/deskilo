// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the VAT is in the price of an order line: asked with the words of an invoice line, on a line with a VAT rate and of a
// server that keeps the answer.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../workspace/providers/workspace_schema_providers.dart';
import '../../domain/purchase_order.dart';
import 'purchase_order_form.dart';

/// The schema from which a server keeps that the VAT is in the price of an order line: the number of the migration that brought it.
@visibleForTesting
const int orderPriceWithVatSince = 1563;

/// Whether the server keeps that the VAT is in a price: by its schema, or because [order] has such a price. False while neither is
/// known: then nothing is asked and nothing is sent.
bool watchOrderPriceWithVat(WidgetRef ref, PurchaseOrder? order) =>
    (ref.watch(currentWorkspaceSchemaProvider) ?? 0) >= orderPriceWithVatSince || (order?.lines.any((l) => l.priceGross) ?? false);

/// What the form of an order says of the VAT in the prices of its lines.
extension PurchaseOrderPriceVat on PurchaseOrderForm {
  /// Whether line [i] is asked if the VAT is in its price: it has a rate, and the server keeps the answer.
  bool asksGross(int i) => keepsPriceWithVat && asksVat(i) && (vatPercents[i] ?? 0) > 0;

  /// Whether the price of line [i] has the VAT in it. A new line has the choice of the line before it as soon as it has a rate.
  bool isGross(int i) => asksGross(i) && starts[i].priceGross;

  /// Whether the VAT is in the price of line [i], for the request; null where the server keeps nothing of it.
  bool? saidGross(int i) => keepsPriceWithVat ? isGross(i) : null;

  /// Says that the VAT is in the price of line [i], or not; the price stays as it is typed.
  void pickGross(int i, {required bool gross}) {
    starts[i] = starts[i].pricedWithVat(gross: gross);
    changes.value++;
  }

  /// The price of [line] before VAT as an article of the supplier keeps it; null where that is no whole cent, or no price.
  int? articlePriceOf(PurchaseOrderLineDraft line) {
    if (line.unitPriceCents < 0) return null;
    if (!(line.priceGross ?? false)) return line.unitPriceCents;
    PurchaseOrderLineDraft one(int cents, {required bool gross}) =>
        PurchaseOrderLineDraft(quantity: 1, unitPriceCents: cents, priceGross: gross, vatRatePercent: line.vatRatePercent);
    final net = one(line.unitPriceCents, gross: true).netCents;
    // an article holds a price before VAT in whole cents: one that does not come back to the price as typed is not remembered
    return one(net, gross: false).amounts.grossCents == line.unitPriceCents ? net : null;
  }
}

/// The switch "The price includes tax" under the price of line [index]; nothing where it is not asked.
class PurchaseOrderPriceVatSwitch extends StatelessWidget {
  const PurchaseOrderPriceVatSwitch({required this.form, required this.index, required this.refresh, super.key});

  final PurchaseOrderForm form;
  final int index;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => form.asksGross(index)
      ? AppSwitchRow(
          key: ValueKey('purchase-order-gross-$index'),
          title: context.l10n.standaloneInvoiceLineGross,
          value: form.isGross(index),
          onChanged: (on) {
            form.pickGross(index, gross: on);
            refresh();
          },
        )
      : const SizedBox.shrink();
}
