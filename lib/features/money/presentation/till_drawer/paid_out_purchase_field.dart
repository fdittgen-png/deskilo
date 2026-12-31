// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4632 -- the purchase a paid-out names, found by typing: each line leads with its supplier (how the cashier knows it),
// then its reference, day and amount. What is typed matches the supplier or the reference, so a purchase older than the
// newest ones is reached too. An empty field names none.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/ui/adaptive/page_measures.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/offer_autocomplete.dart';
import '../../domain/purchase.dart';
import '../../domain/till_drawer_rules.dart';

/// The purchases of [purchases] that [query] names by supplier or reference, newest first; the newest when it is empty.
List<PurchaseSummary> _matching(PaidOutPurchases purchases, String query) {
  final q = foldForSearch(query.trim());
  return [
    for (final p in purchases.choices)
      if (q.isEmpty ||
          foldForSearch(purchases.supplierNames[p.supplierId] ?? '').contains(q) ||
          foldForSearch(p.reference).contains(q))
        p,
  ].take(paidOutPurchasesListed).toList();
}

class PaidOutPurchaseField extends StatefulWidget {
  const PaidOutPurchaseField({super.key, required this.purchases, required this.currency, required this.onChanged});

  final PaidOutPurchases purchases;
  final String currency;

  /// The purchase named, null for none.
  final ValueChanged<String?> onChanged;

  @override
  State<PaidOutPurchaseField> createState() => _PaidOutPurchaseFieldState();
}

class _PaidOutPurchaseFieldState extends State<PaidOutPurchaseField> {
  final _text = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  String _line(BuildContext context, PurchaseSummary p) {
    final format = appFormatOf(context);
    return [
      ?widget.purchases.supplierNames[p.supplierId],
      if (p.reference.isNotEmpty) p.reference,
      if (p.originalDate ?? p.receivedOn case final day?) format.calendarDay(day),
      format.moneyIn(widget.currency).formatMinor(p.grossCents),
    ].join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return OfferAutocomplete<PurchaseSummary>(
      key: const ValueKey('drawer-entry-purchase-search'),
      textEditingController: _text,
      focusNode: _focus,
      displayStringForOption: (p) => _line(context, p),
      optionsBuilder: (value) => _matching(widget.purchases, value.text),
      onSelected: (p) => widget.onChanged(p.id),
      fieldViewBuilder: (context, controller, focusNode, onSubmit) => AppTextField(
        key: const ValueKey('drawer-entry-purchase'),
        controller: controller,
        focusNode: focusNode,
        label: l10n.tillDrawerEntryPurchase,
        helper: l10n.tillDrawerEntryPurchaseSearch,
        // a changed text names no purchase until one is chosen; an empty one names none
        onChanged: (_) => widget.onChanged(null),
      ),
      optionsViewBuilder: (context, onSelected, options) => Align(
        alignment: AlignmentDirectional.topStart,
        child: Card(
          margin: EdgeInsets.zero,
          child: ConstrainedBox(
            // content-fit: the purchases found, a supplier, a reference, a date and an amount on a line, under the field they fill
            constraints: const BoxConstraints(maxHeight: 280, maxWidth: kMessageColumnWidth),
            child: ListView(
              padding: EdgeInsets.zero,
              shrinkWrap: true,
              children: [
                for (final p in options)
                  ListTile(
                    key: ValueKey<String>('drawer-entry-purchase-${p.id}'),
                    title: Text(_line(context, p)),
                    onTap: () => onSelected(p),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
