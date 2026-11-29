// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518, #4521 -- what a purchase order's form starts from, put into its entries: for each line that names an item the supplier sells its
// description, unit, quantity and price (`proposeLine`), and for the order the preferred contact's e-mail and the expected day
// (`proposeOrder`). Each fills only an entry that is still empty (a price and the expected day also while they are still the ones
// proposed before); a price in another currency than the order's is shown, not applied. A read that fails leaves the draft as it was.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/purchase_order_proposals.dart';
import '../../domain/supplier_item_terms.dart';
import '../../providers/supplier_item_terms_provider.dart';
import '../screens/money_view_data.dart';
import 'supplier_order_defaults.dart';

/// What a line was started from.
class LineStart {
  const LineStart({this.price, this.lead, this.elsewhere});

  static const none = LineStart();

  /// The price text the line was given, while it is still what the field holds.
  final String? price;

  /// The days an order of the line's article takes.
  final int? lead;

  /// The article's price in another currency than the order's: shown, not applied.
  final ElsewherePrice? elsewhere;
}

/// What each line of a form was started from, parallel to its items; and the expected day, while it is still the one proposed.
class PurchaseOrderStarts {
  PurchaseOrderStarts(int lines) : _lines = List.generate(lines, (_) => LineStart.none);

  final List<LineStart> _lines;
  DateTime? expectedProposed;

  LineStart operator [](int i) => _lines[i];
  void operator []=(int i, LineStart start) => _lines[i] = start;
  void add() => _lines.add(LineStart.none);
  void removeLast() => _lines.removeLast();
  Iterable<int?> get leads => [for (final s in _lines) s.lead];
}

/// What the starting reads and writes: the entries of the form, its items and supplier, and what it holds of the order.
class OrderStartScope {
  const OrderStartScope({
    required this.starts,
    required this.fields,
    required this.itemIds,
    required this.supplierId,
    required this.workspaceId,
    required this.currency,
    required this.expectedOn,
  });

  final PurchaseOrderStarts starts;
  final FormControllers fields;
  final List<String?> itemIds;
  final String supplierId;
  final String workspaceId;
  final String currency;
  final DateTime? expectedOn;
}

/// What the order itself starts from: the contact whose address went into the recipient entry (null where the entry was kept), and the
/// expected day (null where it is kept).
typedef OrderStartResult = ({String? contactName, DateTime? expectedOn});

const _recipientField = 'email';

String _quantityText(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Puts the proposals of the supplier into the entries of the lines, and, when [order], into the recipient; answers what the order
/// starts from; null when nothing was read or the form moved on while it was read ([stillCurrent]).
Future<OrderStartResult?> startFromSupplier(
  BuildContext context,
  WidgetRef ref,
  OrderStartScope scope, {
  required bool order,
  required bool Function() stillCurrent,
}) async {
  final locale = appFormatOf(context).locale;
  final snapshot = [...scope.itemIds];
  final SupplierDefaults defaults;
  final terms = <SupplierItemTerms?>[];
  try {
    defaults = MoneyViewData.gates(ref).supplierContactsOn
        ? await SupplierOrderDefaults.read(ref, scope.workspaceId, scope.supplierId)
        : (email: null, contactName: null, leadDays: null, orderCurrency: null);
    for (final item in snapshot) {
      terms.add(item == null ? null : await ref.read(supplierItemTermsProvider((workspaceId: scope.workspaceId, supplierId: scope.supplierId, itemId: item)).future));
    }
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the supplier defaults were not read', error: e, stackTrace: st);
    return null; // the person types them as before
  }
  if (!stillCurrent() || snapshot.length != scope.itemIds.length) return null;
  for (var i = 0; i < snapshot.length; i++) {
    if (scope.itemIds[i] == snapshot[i]) _startLine(scope, i, terms[i], defaults, locale);
  }
  return order ? _startOrder(ref, scope, defaults) : null;
}

OrderStartResult _startOrder(WidgetRef ref, OrderStartScope scope, SupplierDefaults defaults) {
  final recipient = scope.fields[_recipientField];
  final expectedOn = scope.expectedOn;
  final proposal = proposeOrder(
    entry: (recipient: recipient.text, expectedOn: expectedOn, expectedIsProposed: expectedOn != null && expectedOn == scope.starts.expectedProposed),
    defaults: defaults,
    lineLeads: scope.starts.leads,
    today: SupplierOrderDefaults.today(ref),
  );
  if (proposal.expectedOn case final day?) scope.starts.expectedProposed = day;
  final email = proposal.email;
  if (email != null) recipient.text = email;
  return (contactName: email == null ? null : proposal.contactName, expectedOn: proposal.expectedOn);
}

void _startLine(OrderStartScope scope, int i, SupplierItemTerms? terms, SupplierDefaults defaults, String locale) {
  final fields = scope.fields;
  final starts = scope.starts;
  final currency = scope.currency;
  final price = fields['price-$i'];
  final proposal = proposeLine(
    entry: (
      description: fields['desc-$i'].text,
      unit: fields['unit-$i'].text,
      quantity: parseDecimalInput(fields['qty-$i'].text, grouping: false)?.toDouble(),
      priceCents: readAmountInput(price.text, locale: locale, currency: currency, allowNegative: false).minor,
      priceIsProposed: starts[i].price != null && starts[i].price == price.text,
    ),
    terms: terms,
    orderCurrency: currency,
    supplier: defaults,
  );
  if (proposal.description case final text?) fields['desc-$i'].text = text;
  if (proposal.unit case final unit?) fields['unit-$i'].text = unit;
  if (proposal.quantity case final quantity?) fields['qty-$i'].text = _quantityText(quantity);
  final cents = proposal.priceCents;
  final text = cents == null ? null : amountInputText(cents, currency: currency, locale: locale);
  if (text != null) price.text = text;
  final kept = starts[i].price == price.text ? starts[i].price : null;
  starts[i] = LineStart(price: text ?? kept, lead: proposal.leadDays, elsewhere: proposal.elsewhere);
}
