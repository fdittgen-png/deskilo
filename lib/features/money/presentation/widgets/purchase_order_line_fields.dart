// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The fields of one line of a purchase order being typed. The table and the card place the same fields, each under the key it always
// had; under them stands what was last paid, whether a new price is remembered for the supplier, and the description.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_new_item.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/item_offer.dart';
import '../../providers/goods_form_provider.dart';
import '../../providers/money_providers.dart' show servicesProvider;
import '../../providers/supplier_billed_provider.dart';
import '../screens/money_view_data.dart';
import 'line_unit_picker.dart';
import 'master_data_pickers.dart';
import 'purchase_order_form.dart';
import 'purchase_order_price_vat.dart';
import 'purchase_order_variant_field.dart';
import 'service_sheet.dart';

/// The fields of line [index] of [form].
class PurchaseOrderLineFields {
  const PurchaseOrderLineFields({required this.form, required this.index, required this.refresh});

  final PurchaseOrderForm form;
  final int index;
  final VoidCallback refresh;

  /// The value that stands for a line of free text: an id is never empty.
  static const _freeText = '';

  /// The catalogue items that are bought, or free text; the last choice makes a new item, and a service beside it where a
  /// new item is goods. The item the line has already stays, and says when it is no longer bought.
  Widget item(BuildContext context) => Consumer(
    builder: (context, ref, _) {
      final l10n = context.l10n;
      final held = form.itemIds[index];
      final gone = ItemOffer.leftPurchase(form.items, held);
      final makes = MoneyViewData.mayManageServices(ref);
      final goods = ref.watch(newGoodsFormProvider);
      return DropdownWithNew(
        dropdownKey: ValueKey('purchase-order-item-$index'),
        newKey: ValueKey('purchase-order-item-new-$index'),
        fieldKey: 'item-$index',
        label: l10n.purchaseOrderItem,
        value: held ?? _freeText,
        helper: gone ? l10n.lineItemNotBought : null,
        items: [
          (_freeText, l10n.purchaseOrderFreeText),
          if (held != null && gone) (held, _nameOf(held) ?? l10n.lineItemNotBought),
          for (final item in ItemOffer.toBuy(form.items)) (item.id, item.name),
        ],
        // who may make services and not goods gets the form for a service, so the words say that
        newLabel: goods == null && MoneyViewData.keepsStock(ref) ? l10n.servicesNew : l10n.stockItemNewTitle,
        onNew: makes ? () => _newItem(context, ref, goods ?? _newService) : null,
        second: makes && goods != null
            ? (
                label: l10n.servicesNew,
                key: ValueKey('purchase-order-service-new-$index'),
                onNew: () => _newItem(context, ref, _newService),
              )
            : null,
        onChanged: (id) => unawaited(form.chooseItem(context, ref, index, id == _freeText ? null : id, refresh)),
      );
    },
  );

  /// The item, and under it the variant of it that is ordered.
  Widget itemAndVariant(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [item(context), PurchaseOrderVariantField(form: form, index: index, refresh: refresh)],
  );

  /// What an item that is no longer offered is called: its own name, else what the line says of it; null for neither.
  String? _nameOf(String id) {
    final said = form.fields['desc-$index'].text.trim();
    return form.items.where((i) => i.id == id).firstOrNull?.name ?? (said.isEmpty ? null : said);
  }

  /// Opens the form for a new service; the id of what it made.
  static Future<String?> _newService(BuildContext context, WidgetRef ref, {required String workspaceId}) =>
      ServiceEditor.open(context, ref, workspaceId: workspaceId);

  /// Makes a new item in the form [open] and puts it on the line; a form that is left changes nothing.
  Future<void> _newItem(BuildContext context, WidgetRef ref, NewGoodsForm open) async {
    final id = await open(context, ref, workspaceId: form.workspaceId);
    if (id == null || !context.mounted) return;
    form.items = await ref.read(servicesProvider.future);
    if (context.mounted) await form.chooseItem(context, ref, index, id, refresh);
  }

  /// How many are ordered.
  Widget quantity(BuildContext context) => AppTextField(
    key: ValueKey('purchase-order-qty-$index'),
    controller: form.fields['qty-$index'],
    fieldKey: 'qty-$index',
    label: context.l10n.purchasesQuantity,
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
  );

  /// The unit the quantity and the price are in.
  Widget unit(BuildContext context) => LineUnitPicker(
    use: LineUnitUse.buy,
    key: ValueKey('purchase-order-unit-$index'),
    workspaceId: form.workspaceId,
    itemId: form.itemIds[index],
    supplierId: form.supplierId,
    value: form.fields['unit-$index'].text,
    label: context.l10n.scheduleUnitLabel,
    errorText: form.shown['unit-$index'],
    onChanged: (code) {
      form.pickUnit(index, code);
      refresh();
    },
  );

  /// The price of one unit: before VAT where the line has a rate to pick and its VAT is not in the price, else what is paid.
  Widget price(BuildContext context) => AppAmountField(
    key: ValueKey('purchase-order-price-$index'),
    controller: form.fields['price-$index'],
    fieldKey: 'price-$index',
    label: asksVat && !form.isGross(index) ? context.l10n.purchaseOrderColumnPrice : context.l10n.purchaseOrderColumnPriceWithTax,
    helper: switch (form.starts[index].elsewhere) {
      final other? => context.l10n.purchaseOrderPriceElsewhere(
        appFormatOf(context).moneyIn(other.currency).formatMinor(other.cents),
        form.currency,
      ),
      null => null,
    },
    currency: form.currency,
    allowNegative: false,
  );

  /// Whether the line has a VAT rate to pick (see [PurchaseOrderForm.asksVat]).
  bool get asksVat => form.asksVat(index);

  /// The VAT rate, proposed or picked; only where the line [asksVat].
  Widget vat(BuildContext context) => VatRatePicker(
    key: ValueKey('purchase-order-vat-$index'),
    rateId: form.vatRateIds[index],
    percent: form.vatPercents[index],
    label: context.l10n.purchaseOrderSummaryVat,
    fieldKey: 'vat-$index',
    percentFirst: true,
    undecided: !form.starts[index].vatDecided,
    onChanged: (rate) {
      form.pickVat(index, rate);
      refresh();
    },
  );

  /// What the line comes to at its price, following what is typed.
  Widget total(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: form.changes,
    builder: (context, _, _) {
      final format = appFormatOf(context);
      final texts = Theme.of(context).textTheme;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(context.l10n.purchasesTotal, style: texts.bodySmall),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              format.moneyIn(form.currency).formatMinor(form.totalOf(index, format.locale)),
              key: ValueKey('purchase-order-total-$index'),
              style: texts.bodyLarge,
            ),
          ),
        ],
      );
    },
  );

  /// Removes the line; nothing while it is the only one.
  Widget remove(BuildContext context) => form.lines == 1
      ? const SizedBox.shrink()
      : IconButton(
          key: ValueKey('purchase-order-remove-$index'),
          tooltip: context.l10n.purchaseOrderRemoveLine,
          icon: const Icon(Icons.delete_outline),
          onPressed: () {
            form.removeLine(index);
            refresh();
          },
        );

  /// What stands under the fields: whether the VAT is in the price, what was last paid, whether the price is remembered, and the
  /// description.
  Widget notes(BuildContext context) {
    final named = form.itemIds[index] != null;
    final open = form.showsDescription(index);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PurchaseOrderPriceVatSwitch(form: form, index: index, refresh: refresh),
        if (named)
          Wrap(
            spacing: AppSpacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PurchaseOrderLastPaid(form: form, index: index),
              PurchaseOrderRememberTick(form: form, index: index, refresh: refresh),
              TextButton.icon(
                key: ValueKey('purchase-order-describe-$index'),
                onPressed: () {
                  form.starts[index] = form.starts[index].describing(open: !open);
                  refresh();
                },
                icon: Icon(open ? Icons.expand_less : Icons.expand_more),
                label: Text(context.l10n.purchasesDescription),
              ),
            ],
          ),
        if (open) ...[
          const FormGap.small(),
          AppTextField(
            key: ValueKey('purchase-order-desc-$index'),
            controller: form.fields['desc-$index'],
            fieldKey: 'desc-$index',
            label: context.l10n.purchaseOrderDescription,
            maxLength: TextLimits.orderLineDescription,
          ),
        ],
      ],
    );
  }
}

/// "Last paid 215.00 on 22 Dec": what the supplier's latest bills say of the item of a line; nothing where they say nothing, or
/// cannot be read.
class PurchaseOrderLastPaid extends ConsumerWidget {
  const PurchaseOrderLastPaid({required this.form, required this.index, super.key});

  final PurchaseOrderForm form;
  final int index;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (itemId, supplierId) = (form.itemIds[index], form.supplierId);
    if (itemId == null || supplierId == null) return const SizedBox.shrink();
    final billed = ref.watch(supplierBilledProvider((workspaceId: form.workspaceId, supplierId: supplierId))).value;
    final last = billed?.lastPaid(itemId, form.fields['unit-$index'].text);
    if (last == null) return const SizedBox.shrink();
    final format = appFormatOf(context);
    return Text(
      context.l10n.purchaseOrderLastPaid(format.moneyIn(last.currency).formatMinor(last.unitNetCents), format.calendarDay(last.day)),
      key: ValueKey('purchase-order-last-paid-$index'),
      style: Theme.of(context).textTheme.bodySmall,
    );
  }
}

/// "Remember for this supplier", ticked, where the price or the unit of a line is not the one of the supplier's article.
class PurchaseOrderRememberTick extends StatelessWidget {
  const PurchaseOrderRememberTick({required this.form, required this.index, required this.refresh, super.key});

  // content-fit: the words of the tick in the longest of the five languages, on one line beside "Last paid"
  static const double _maxWidth = 300;

  final PurchaseOrderForm form;
  final int index;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: form.changes,
    builder: (context, _, _) => form.newTerms(index, appFormatOf(context).locale) == null
        ? const SizedBox.shrink()
        : ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxWidth),
            child: CheckboxListTile(
              key: ValueKey('purchase-order-remember-$index'),
              contentPadding: EdgeInsets.zero,
              dense: true,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(context.l10n.purchaseOrderRemember),
              value: form.starts[index].remembers,
              onChanged: (on) {
                form.starts[index] = form.starts[index].remembering(on: on ?? false);
                refresh();
              },
            ),
          ),
  );
}
