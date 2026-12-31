// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4518, #4521 -- what a purchase order's form starts from, put into its entries: for each line that names an item the supplier sells its
// description, unit, quantity and price (`proposeLine`), and for the order the preferred contact's e-mail and the expected day
// (`proposeOrder`). Each fills only an entry that is still empty (a price and the expected day also while they are still the ones
// proposed before); a price in another currency than the order's is shown, not applied. A read that fails leaves the draft as it was.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_proposals.dart';
import '../../domain/service_item.dart';
import '../../domain/supplier_contact.dart';
import '../../domain/supplier_item_terms.dart';
import '../../providers/item_rates_provider.dart';
import '../../providers/line_unit_offer.dart';
import '../../providers/money_providers.dart' show vatRatesProvider;
import '../../providers/supplier_billed_provider.dart';
import '../../providers/supplier_item_terms_provider.dart';
import '../../providers/supplier_providers.dart' show supplierCountryProvider;
import '../screens/money_view_data.dart';
import 'supplier_order_defaults.dart';

/// What a line was started from.
class LineStart {
  const LineStart({
    this.price,
    this.lead,
    this.elsewhere,
    this.description,
    this.vatDecided = false,
    this.statedVat = false,
    this.vatProposed,
    this.article,
    this.articleRead = false,
    this.remembers = true,
    this.describes,
    this.priceGross = false,
  });

  static const none = LineStart();

  /// The price text the line was given, while it is still what the field holds.
  final String? price;

  /// The days an order of the line's article takes.
  final int? lead;

  /// The article's price in another currency than the order's: shown, not applied.
  final ElsewherePrice? elsewhere;

  /// #5226 -- the description the line was given from its item, while it is still what the field holds: another item replaces
  /// it; a description typed by the person is kept.
  final String? description;

  /// #5226 -- whether the line's VAT was decided: a rate, or "No VAT" picked on purpose (a stored line's is).
  final bool vatDecided;

  /// Whether the line was stored with a rate: it keeps it, and the field to change it, also in a business that charges no VAT now.
  final bool statedVat;

  /// The id of the rate the line was proposed, while it is still the one it holds: another item or supplier replaces it; a rate
  /// the person picked is kept.
  final String? vatProposed;

  /// What the supplier's article said when the line was started; null where there is none, or none was read ([articleRead]).
  final SupplierItemTerms? article;

  /// Whether the article of the line's item was asked for: only then can the line differ from it.
  final bool articleRead;

  /// Whether what is new on the line is to be remembered for the supplier.
  final bool remembers;

  /// Whether the person opened the description of a line that names an item, or closed it; null while they did neither.
  final bool? describes;

  /// Whether the VAT is in the price of the line; it counts only while the line has a VAT rate.
  final bool priceGross;

  /// The line after the person picked a rate, or "No VAT".
  LineStart decided() => _with(vat: (decided: true, proposed: null));

  /// The line under the proposed rate [rateId]; null leaves it undecided.
  LineStart proposedVat(String? rateId) => _with(vat: (decided: rateId != null, proposed: rateId));

  /// The line whose description was given as [text] from its item.
  LineStart described(String? text) => _with(description: () => text);

  /// The line whose price has the VAT in it, or not.
  LineStart pricedWithVat({required bool gross}) => _with(priceGross: gross);

  /// The line whose supplier's article was read as [terms].
  LineStart ofArticle(SupplierItemTerms? terms) => _with(article: () => terms);

  /// The line whose new price is to be remembered for the supplier, or not.
  LineStart remembering({required bool on}) => _with(remembers: on);

  /// The line with its description open, or closed.
  LineStart describing({required bool open}) => _with(describes: open);

  /// The same start with other parts.
  LineStart _with({
    ({bool decided, String? proposed})? vat,
    SupplierItemTerms? Function()? article,
    bool? remembers,
    bool? describes,
    String? Function()? description,
    bool? priceGross,
  }) => LineStart(
    price: price,
    lead: lead,
    elsewhere: elsewhere,
    description: description == null ? this.description : description(),
    vatDecided: vat == null ? vatDecided : vat.decided,
    statedVat: statedVat,
    vatProposed: vat == null ? vatProposed : vat.proposed,
    article: article == null ? this.article : article(),
    articleRead: article != null || articleRead,
    remembers: remembers ?? this.remembers,
    describes: describes ?? this.describes,
    priceGross: priceGross ?? this.priceGross,
  );
}

/// What each line of a form was started from, parallel to its items; and the expected day, while it is still the one proposed.
class PurchaseOrderStarts {
  /// The starts of [lines] lines of [order], null for a new one. The VAT of an order already saved is decided: a line that
  /// names a rate keeps it. The address it goes to is given.
  PurchaseOrderStarts.of(PurchaseOrder? order, int lines)
    : stored = order != null,
      given = order == null || order.recipientEmail.isEmpty ? null : (supplierId: order.supplierId, sent: order.recipientEmail),
      _lines = List.generate(lines, (i) => order == null ? LineStart.none : LineStart(vatDecided: true, statedVat: order.lines[i].statesVat, priceGross: order.lines[i].priceGross));

  /// Whether the order was saved before: then it keeps its address when another supplier is chosen.
  final bool stored;

  final List<LineStart> _lines;
  DateTime? expectedProposed;

  /// The invented address the recipient entry shows while the app is being filmed, and the true one it stands for; null
  /// while the entry holds its own words.
  ({String shown, String sent})? standIn;

  /// The address the recipient entry was given, as it is, and the supplier it belongs to: by the preferred contact, or by
  /// the order as it was stored; null while the person is the only one who wrote there.
  ({String supplierId, String sent})? given;

  /// Lets the recipient entry of [fields] follow recording when it is switched while the form is open: the address a
  /// contact or the stored order gave leaves the entry while the app is [filming], still saved, and is back when filming
  /// ends. What the person typed stays.
  void follow(FormControllers fields, {required bool filming}) {
    final address = given;
    final entry = fields[_recipientField];
    if (address == null || recipientOf(entry.text) != address.sent) return;
    // empty until the invented contact is read (standInFor): the true address is gone from the page at once
    standIn = filming ? (shown: '', sent: address.sent) : null;
    entry.text = filming ? '' : address.sent;
  }

  /// Shows the address of the invented [contact] in the recipient entry of [fields] where [follow] emptied it.
  void standInFor(SupplierContact contact, FormControllers fields) {
    final hidden = standIn;
    if (hidden == null) return;
    standIn = (shown: contact.email, sent: hidden.sent);
    fields[_recipientField].text = contact.email;
  }

  /// The address an order is saved with when its entry reads [entry]: the true one where an invented one stands for it.
  String recipientOf(String entry) => switch (standIn) {
    final s? when s.shown == entry => s.sent,
    _ => entry,
  };

  LineStart operator [](int i) => _lines[i];
  void operator []=(int i, LineStart start) => _lines[i] = start;

  /// Adds a line at the end that has the choice of the line before it: whether the VAT is in its price.
  void add() => _lines.add(LineStart(priceGross: _lines.lastOrNull?.priceGross ?? false));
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

  /// Puts the proposals of the supplier into the entries of the lines, and, when [order], into the recipient; answers what the order
  /// starts from; null when nothing was read or the form moved on while it was read ([stillCurrent]).
  Future<OrderStartResult?> start(BuildContext context, WidgetRef ref, {required bool order, required bool Function() stillCurrent}) async {
    final locale = appFormatOf(context).locale;
    final snapshot = [...itemIds];
    // the invented address of the supplier chosen before cannot be edited: it leaves with its supplier, also when nothing is read;
    // the address of a stored order is the order's own
    if (order && starts.standIn != null && !starts.stored && starts.given?.supplierId != supplierId) {
      fields[_recipientField].clear();
      starts
        ..standIn = null
        ..given = null;
    }
    final SupplierDefaults defaults;
    SupplierContact? contact;
    final terms = <SupplierItemTerms?>[];
    var filming = ref.read(recordingPrivacyProvider);
    try {
      defaults = MoneyViewData.gates(ref).supplierContactsOn
          ? await SupplierOrderDefaults.read(ref, workspaceId, supplierId)
          : (email: null, contactName: null, leadDays: null, orderCurrency: null);
      if (order && defaults.email != null) contact = await SupplierOrderDefaults.shownContact(ref, workspaceId, supplierId);
      for (final item in snapshot) {
        terms.add(item == null ? null : await ref.read(supplierItemTermsProvider((workspaceId: workspaceId, supplierId: supplierId, itemId: item)).future));
      }
      // filming was switched while this was read: the contact is the one the pages show now
      while (contact != null && ref.read(recordingPrivacyProvider) != filming) {
        filming = !filming;
        contact = await SupplierOrderDefaults.shownContact(ref, workspaceId, supplierId);
      }
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the supplier defaults were not read', error: e, stackTrace: st);
      return null; // the person types them as before
    }
    if (!stillCurrent() || snapshot.length != itemIds.length) return null;
    for (var i = 0; i < snapshot.length; i++) {
      if (itemIds[i] == snapshot[i]) _startLine(this, i, terms[i], defaults, locale);
    }
    return order ? _startOrder(ref, this, defaults, contact) : null;
  }
}

/// What the order itself starts from: the contact, as the page names it, whose address went into the recipient entry
/// (null where the entry was kept), and the expected day (null where it is kept).
typedef OrderStartResult = ({String? contactName, DateTime? expectedOn});

const _recipientField = 'email';

String _quantityText(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toString();

/// Puts the proposals for the order itself into its entries; [contact] is the preferred contact as the page shows it.
OrderStartResult _startOrder(WidgetRef ref, OrderStartScope scope, SupplierDefaults defaults, SupplierContact? contact) {
  final recipient = scope.fields[_recipientField];
  final expectedOn = scope.expectedOn;
  final proposal = proposeOrder(
    // an address that is only hidden is there all the same: no other one is proposed
    entry: (recipient: scope.starts.recipientOf(recipient.text), expectedOn: expectedOn, expectedIsProposed: expectedOn != null && expectedOn == scope.starts.expectedProposed),
    defaults: defaults,
    lineLeads: scope.starts.leads,
    today: SupplierOrderDefaults.today(ref),
  );
  if (proposal.expectedOn case final day?) scope.starts.expectedProposed = day;
  final email = proposal.email;
  if (email != null) {
    final shown = contact?.email ?? email;
    if (shown != email) scope.starts.standIn = (shown: shown, sent: email);
    scope.starts.given = (supplierId: scope.supplierId, sent: email);
    recipient.text = shown;
  }
  return (contactName: email == null ? null : contact?.name ?? proposal.contactName, expectedOn: proposal.expectedOn);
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
  starts[i] = LineStart(
    price: text ?? kept,
    lead: proposal.leadDays,
    elsewhere: proposal.elsewhere,
    description: starts[i].description,
    vatDecided: starts[i].vatDecided,
    statedVat: starts[i].statedVat,
    vatProposed: starts[i].vatProposed,
    article: terms,
    articleRead: scope.itemIds[i] != null,
    remembers: starts[i].remembers,
    describes: starts[i].describes,
    // what the supplier's article holds is a price before VAT
    priceGross: text == null && starts[i].priceGross,
  );
}

/// The unit a line that names an item starts in: the one the supplier sells it in, else its default purchase unit; null where a unit the
/// item converts from is already chosen.
Future<String?> startUnitOf(
  ProviderContainer container, {
  required String workspaceId,
  required String? supplierId,
  required String itemId,
  required String Function() unitNow,
}) async {
  final found = await readLineUnitOffer(container, workspaceId: workspaceId, itemId: itemId, supplierId: supplierId, use: LineUnitUse.buy);
  final start = found.startUnit;
  final chosen = unitNow();
  final keeps = start == null || (chosen.isNotEmpty && found.units.any((u) => u.code == chosen));
  return keeps ? null : start;
}

/// The VAT rate a line that names [item] is proposed (see [proposeVatRate]); null where nothing says one, or what says it cannot be read.
Future<VatRate?> lineVatOf(
  ProviderContainer container, {
  required String workspaceId,
  required String homeCountry,
  required String? supplierId,
  required ServiceItem item,
}) async {
  try {
    final group = (await container.read(itemRatesInForceProvider(workspaceId).future))[item.id]?.purchase;
    final country = supplierId == null ? '' : await container.read(supplierCountryProvider((workspaceId: workspaceId, supplierId: supplierId)).future);
    VatRate? propose([double? billed]) => proposeVatRate(
      rates: container.read(vatRatesProvider).value ?? const [], // empty-ok: without the rates none is proposed
      place: SupplierPlace.of(supplier: country, business: homeCountry),
      groupRateId: group,
      itemRateId: item.vatRateId,
      lastBillPercent: billed,
    );
    final known = propose();
    if (known != null || supplierId == null) return known;
    // the bills are read only where nothing nearer says a rate
    final billed = await container.read(supplierBilledProvider((workspaceId: workspaceId, supplierId: supplierId)).future);
    return propose(billed.vatPercentOf(item.id));
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the VAT rate of an order line was not proposed', error: e, stackTrace: st);
    return null; // the person picks it
  }
}
