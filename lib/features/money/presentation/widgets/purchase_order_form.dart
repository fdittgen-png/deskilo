// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The state of the purchase order form: the supplier, the expected delivery, a note, where it is e-mailed, and its lines (a
// catalogue item or free text, the quantity, the unit, the unit price before VAT and the VAT rate, undecided until one is proposed
// or picked; in a business that charges no VAT the price is what it pays and there is no rate). The draft is checked first (`PurchaseOrderDraft.problems`), each problem under its field; a retry of the same entries
// sends the same request id, so it never saves twice. Its fields are in purchase_order_fields.dart and purchase_order_lines_editor.dart,
// its totals in purchase_order_totals.dart; both follow [PurchaseOrderForm.changes].
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/format/amount_input.dart';
import '../../../../core/format/decimal_input.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/line_unit.dart';
import '../../domain/line_variant.dart';
import '../../domain/order_line_variant.dart';
import '../../domain/purchase_order.dart';
import '../../domain/purchase_order_proposals.dart';
import '../../domain/service_item.dart';
import '../../providers/agreed_articles_provider.dart';
import '../../providers/credit_providers.dart' show businessChargesVatProvider;
import '../../providers/item_variants_provider.dart';
import '../../providers/line_unit_offer.dart';
import '../../providers/money_providers.dart' show vatRatesProvider;
import '../../providers/supplier_item_terms_provider.dart';
import '../screens/money_view_data.dart';
import 'line_unit_picker.dart' show unitIsListed;
import 'master_data_pickers.dart';
import 'purchase_order_price_vat.dart';
import 'purchase_order_project.dart';
import 'purchase_order_starts.dart';

/// The form's state: its controllers, the chosen supplier, date and items,
/// and the request id the current entries go under.
class PurchaseOrderForm {
  PurchaseOrderForm(this.order, this.items, this.currency, String locale, {required this.workspaceId})
    : supplierId = order?.supplierId,
      expectedOn = order?.expectedOn,
      lines = order == null ? 1 : order.lines.length,
      itemIds = [
        if (order == null) null,
        for (final l in order?.lines ?? const <PurchaseOrderLine>[])
          l.serviceId,
      ],
      variants = [
        if (order == null) const OrderLineVariant.none(),
        for (final l in order?.lines ?? const <PurchaseOrderLine>[]) OrderLineVariant.of(l),
      ],
      vatPercents = [
        if (order == null) null,
        for (final l in order?.lines ?? const <PurchaseOrderLine>[])
          l.vatRatePercent,
      ],
      vatRateIds = [
        if (order == null) null,
        for (final l in order?.lines ?? const <PurchaseOrderLine>[])
          l.vatRateId,
      ],
      fields = FormControllers({
        'note': order?.note ?? '',
        'email': order?.recipientEmail ?? '',
        for (final (i, l)
            in (order?.lines ?? const <PurchaseOrderLine>[]).indexed) ...{
          'desc-$i': l.description,
          'qty-$i': _qtyText(l.quantity),
          'unit-$i': l.unit,
          'price-$i': amountInputText(
            l.unitPriceCents,
            currency: currency,
            locale: locale,
          ),
        },
      });

  final PurchaseOrder? order;

  /// The items a line can name; a new one is added to them.
  List<ServiceItem> items;

  /// The business whose units and VAT rates the lines are picked from (#4471).
  final String workspaceId;

  /// The order's currency (a new order's is the space's).
  final String currency;
  final FormControllers fields;
  String? supplierId;

  /// #4518 -- the preferred purchasing contact whose address the recipient was filled in from; null when it was typed.
  String? recipientFrom;

  /// #4521 -- what each line and the expected day were started from (see `startFromSupplier`).
  late final PurchaseOrderStarts starts = PurchaseOrderStarts.of(order, lines);

  /// The project the order is for, as it was stored and as it is chosen now.
  late final PurchaseOrderProject project = PurchaseOrderProject(order?.projectId);
  DateTime? expectedOn;
  DateInputProblem? expectedProblem;
  int lines;
  final List<String?> itemIds;

  /// What each line says of the variant of its item.
  final List<OrderLineVariant> variants;

  /// The variants in use of the item of each line, as they were read where the form is built.
  List<AsyncValue<List<LineVariant>>> _variantOffers = const [];

  /// The VAT percent of each line: none, or the percent of the rate that was picked (#4471).
  final List<double?> vatPercents;

  /// The rate each line holds, by identity; null for none, or for a line stored before it named a rate (#4479).
  final List<String?> vatRateIds;

  /// What each line offers as its unit (#4545), read where the form is built.
  List<LineUnitOffer> _unitOffers = const [];
  List<VatRate>? _ratesOffered;

  /// Whether the business charges VAT; true while that is not known, so that nothing is decided for the person.
  bool _chargesVat = true;

  /// Whether the server keeps that the VAT is in a price (see [PurchaseOrderPriceVat]).
  bool keepsPriceWithVat = false;

  /// The last check's problems, for the fields that are not text fields
  /// (the supplier picker reads its own here).
  FieldErrors shown = const {};

  /// Bumped when an entry that the summary shows changes: a quantity, a
  /// price, a rate, or the number of lines.
  final ValueNotifier<int> changes = ValueNotifier(0);
  final Set<TextEditingController> _watched = {};

  void _bump() => changes.value++;

  /// Watches the entries of every line the form shows, once each.
  void _watchLines() {
    for (var i = 0; i < lines; i++) {
      for (final k in const ['qty', 'price']) {
        final c = fields['$k-$i'];
        if (_watched.add(c)) c.addListener(_bump);
      }
    }
  }

  /// What is typed as the address the order is mailed to.
  TextEditingController get emailField => fields['email'];

  /// What is typed as the note of the order.
  TextEditingController get noteField => fields['note'];

  /// The address the order is to be mailed to, as it stands in the form.
  String get typedAddress => fields.values['email'] ?? '';

  /// #4518, #4521 -- what the order and its lines start from (see `startFromSupplier`); the order's own part is put in here.
  Future<void> _propose(BuildContext context, WidgetRef ref, VoidCallback refresh, {bool order = false}) async {
    final supplier = supplierId;
    if (supplier == null) return;
    final scope = OrderStartScope(
      starts: starts,
      fields: fields,
      itemIds: itemIds,
      supplierId: supplier,
      workspaceId: workspaceId,
      currency: currency,
      expectedOn: expectedOn,
    );
    final started = await scope.start(context, ref, order: order, stillCurrent: () => supplierId == supplier);
    if (started?.contactName != null || typedAddress.isEmpty) recipientFrom = started?.contactName;
    if (started?.expectedOn case final day?) expectedOn = day;
    refresh();
  }

  /// Disposes what the form holds; once, with the page.
  void dispose() {
    fields.dispose();
    changes.dispose();
  }

  PurchaseOrderDraft? _attempted;
  String _requestId = newRequestId();

  static String _qtyText(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  static double? _number(String text) =>
      parseDecimalInput(text, grouping: false)?.toDouble();

  PurchaseOrderDraft draft(String locale) => PurchaseOrderDraft(
    orderId: order?.id,
    expectedRevision: order?.revision ?? 0,
    supplierId: supplierId,
    expectedOn: expectedOn,
    note: fields.values['note'] ?? '',
    recipientEmail: starts.recipientOf(typedAddress),
    project: project.said,
    lines: [
      for (var i = 0; i < lines; i++)
        PurchaseOrderLineDraft(
          serviceId: itemIds[i],
          variantId: variants[i].id,
          saysVariant: asksVariant(i) || (itemIds[i] != null && variants[i].changed && variantsOffered(i).settled == null),
          description: fields['desc-$i'].text,
          quantity: _number(fields['qty-$i'].text) ?? 0,
          unit: fields['unit-$i'].text,
          unitPriceCents:
              readAmountInput(
                fields['price-$i'].text,
                locale: locale,
                currency: currency,
                allowNegative: false,
              ).minor ??
              -1,
          priceGross: saidGross(i),
          vatRatePercent: asksVat(i) ? vatPercents[i] : null,
          vatRateId: asksVat(i) ? vatRateIds[i] : null,
          vatDecided: !asksVat(i) || starts[i].vatDecided,
        ),
    ],
  );

  /// The variants in use of the item of line [i], as they were read.
  AsyncValue<List<LineVariant>> variantsOffered(int i) => i < _variantOffers.length ? _variantOffers[i] : const AsyncData([]);

  /// Whether line [i] shows the choice of a variant: its item has some in use, or the line names one.
  bool asksVariant(int i) => itemIds[i] != null && (variants[i].id != null || (variantsOffered(i).settled?.isNotEmpty ?? false));

  /// Puts line [i] on the variant [id]; null leaves it open.
  void pickVariant(int i, String? id) {
    variants[i] = variants[i].choosing(id);
    shown = {...shown}..remove('variant-$i');
  }

  /// Whether line [i] has a VAT rate to pick: in a business that charges VAT, and on a line that was stored with a rate.
  bool asksVat(int i) => _chargesVat || starts[i].statedVat;

  /// Whether any line has a VAT rate to pick: else the order says nothing of VAT.
  bool get asksAnyVat => [for (var i = 0; i < lines; i++) asksVat(i)].contains(true);

  /// Same entries: same id (a lost answer is replayed, not doubled).
  String requestFor(PurchaseOrderDraft d) {
    final key = d.toPayload().toString();
    if (_attempted == null || _attempted!.toPayload().toString() != key) {
      _requestId = newRequestId();
    }
    _attempted = d;
    return _requestId;
  }

  /// Each problem of the draft under its field.
  FieldErrors errors(AppLocalizations l10n, String locale) {
    final d = draft(locale);
    final out = <String, String>{};
    if (expectedProblem case final problem?) {
      out['expected'] = dateInputProblemText(l10n, problem);
    }
    if (d.problems.contains(PurchaseOrderProblem.noSupplier)) out['supplier'] = l10n.purchaseOrderNeedsSupplier;
    if (d.problems.contains(PurchaseOrderProblem.recipientEmail)) out['email'] = l10n.purchaseOrderBadEmail;
    for (final (i, l) in d.lines.indexed) {
      final one = PurchaseOrderDraft(supplierId: 'x', lines: [l]).problems;
      if (one.contains(PurchaseOrderProblem.lineDescription)) {
        out['desc-$i'] = l10n.purchaseOrderNeedsDescription;
      }
      if (one.contains(PurchaseOrderProblem.lineQuantity)) {
        out['qty-$i'] = l10n.purchaseOrderNeedsQuantity;
      } else if (one.contains(PurchaseOrderProblem.lineQuantityDecimals)) {
        out['qty-$i'] = l10n.purchaseOrderQuantityDecimals;
      }
      if (one.contains(PurchaseOrderProblem.linePrice)) {
        out['price-$i'] = l10n.purchaseOrderNeedsPrice;
      }
      if (one.contains(PurchaseOrderProblem.lineVatRate)) {
        out['vat-$i'] = l10n.purchaseOrderBadVatRate;
      } else if (one.contains(PurchaseOrderProblem.lineVatUndecided)) {
        out['vat-$i'] = l10n.purchaseOrderVatUndecided; // #5226 -- "No VAT" is a choice, never what an untouched line means
      } else if (_ratesOffered case final rates? when !vatRateIsListed(rates, l.vatRateId, l.vatRatePercent)) {
        out['vat-$i'] = l10n.masterDataUnlisted;
      }
      if (i < _unitOffers.length && !_unitOffers[i].loading && !unitIsListed(_unitOffers[i].units, l.unit)) out['unit-$i'] = l10n.masterDataUnlisted;
    }
    shown = out;
    return out;
  }

  /// Reads what the pickers offer, for the checks and the fields; called where the form is built.
  void watch(WidgetRef ref) {
    _watchLines();
    _chargesVat = ref.watch(businessChargesVatProvider);
    keepsPriceWithVat = watchOrderPriceWithVat(ref, order);
    offersRemembering = ref.watch(agreedArticleSaverProvider) != null;
    _unitOffers = [
      for (final id in itemIds)
        ref.watch(lineUnitOfferProvider((workspaceId: workspaceId, itemId: id, supplierId: supplierId, use: LineUnitUse.buy, builtIn: const <LineUnit>[]))),
    ];
    _variantOffers = [
      for (final id in itemIds)
        if (id == null) const AsyncData([]) else ref.watch(itemVariantsProvider((workspaceId: workspaceId, itemId: id))),
    ];
    _ratesOffered = switch (ref.watch(vatRatesProvider)) {
      AsyncData(:final value) => [
        for (final r in value) if (r.active) r,
      ],
      _ => null,
    };
  }

  /// Chooses [supplier]: a new order and its lines start from it, a rate that was proposed follows it.
  Future<void> chooseSupplier(BuildContext context, WidgetRef ref, String? supplier, VoidCallback refresh) async {
    supplierId = supplier;
    refresh();
    if (supplier == null || order != null) return;
    final container = ProviderScope.containerOf(context);
    final home = MoneyViewData.homeCountry(ref);
    await _propose(context, ref, refresh, order: true);
    for (final (i, itemId) in [...itemIds].indexed) {
      if (itemId != null) await _proposeVat(container, home, i, itemId);
    }
    refresh();
  }

  /// Puts [itemId] on line [i], or makes it a line of free text.
  Future<void> chooseItem(BuildContext context, WidgetRef ref, int i, String? itemId, VoidCallback refresh) async {
    if (itemIds[i] != itemId) variants[i] = OrderLineVariant.ofAnotherItem;
    itemIds[i] = itemId;
    refresh();
    if (itemId != null) await _startLine(context, ref, i, itemId, refresh);
  }

  /// A line that names an item starts from the supplier's article, then in the unit and under the VAT rate it is bought with.
  /// It is described as the item, unless the person typed a description: one given from the item before gives way to the new
  /// item's.
  Future<void> _startLine(BuildContext context, WidgetRef ref, int i, String itemId, VoidCallback refresh) async {
    final container = ProviderScope.containerOf(context);
    final home = MoneyViewData.homeCountry(ref);
    final desc = fields['desc-$i'];
    final given = desc.text.isEmpty || desc.text == starts[i].description;
    if (given) desc.text = '';
    if (supplierId != null) await _propose(context, ref, refresh, order: true);
    if (!context.mounted || !_holds(i, itemId)) return;
    final unit = await startUnitOf(container, workspaceId: workspaceId, supplierId: supplierId, itemId: itemId, unitNow: () => fields['unit-$i'].text);
    if (!_holds(i, itemId)) return;
    if (given && desc.text.isEmpty) desc.text = _itemOf(itemId)?.name ?? '';
    if (given) starts[i] = starts[i].described(desc.text);
    if (unit != null) fields['unit-$i'].text = unit;
    await _proposeVat(container, home, i, itemId);
    refresh();
  }

  /// Whether line [i] still names [itemId]: lines are removed and changed while something is read.
  bool _holds(int i, String itemId) => i < lines && itemIds[i] == itemId;

  ServiceItem? _itemOf(String id) => items.where((s) => s.id == id).firstOrNull;

  /// Puts line [i] under the rate its item is proposed; a rate or "No VAT" the person picked is kept, one proposed before is not.
  /// A line that asks for no rate is proposed none.
  Future<void> _proposeVat(ProviderContainer container, String homeCountry, int i, String itemId) async {
    final item = _itemOf(itemId);
    if (item == null || !asksVat(i) || _vatPicked(i)) return;
    final supplier = supplierId;
    final rate = await lineVatOf(container, workspaceId: workspaceId, homeCountry: homeCountry, supplierId: supplier, item: item);
    if (!_holds(i, itemId) || supplierId != supplier || _vatPicked(i)) return;
    _setVat(i, rate);
    starts[i] = starts[i].proposedVat(rate?.id);
  }

  bool _vatPicked(int i) => starts[i].vatDecided && starts[i].vatProposed == null;

  void _setVat(int i, VatRate? rate) {
    vatPercents[i] = rate?.percent;
    vatRateIds[i] = rate?.id;
    _bump();
  }

  /// Puts line [i] under the [rate] the person picked; null is "No VAT", and then no VAT is in its price.
  void pickVat(int i, VatRate? rate) {
    _setVat(i, rate);
    starts[i] = starts[i].decided();
    if (!asksGross(i)) starts[i] = starts[i].pricedWithVat(gross: false);
  }

  /// Puts line [i] in the unit [code].
  void pickUnit(int i, String code) {
    fields['unit-$i'].text = code;
    shown = {...shown}..remove('unit-$i');
    _bump();
  }

  bool get takesMoreLines => lines < PurchaseOrderLimits.maxLines;

  /// Adds an empty line at the end; whether the VAT is in its price is taken over from the line before it.
  void addLine() {
    lines++;
    itemIds.add(null);
    variants.add(const OrderLineVariant.none());
    starts.add();
    vatPercents.add(null);
    vatRateIds.add(null);
    _bump();
  }

  /// Removes line [i]: the later lines move up.
  void removeLine(int i) {
    for (var j = i; j < lines - 1; j++) {
      for (final k in ['desc', 'qty', 'unit', 'price']) {
        fields['$k-$j'].text = fields['$k-${j + 1}'].text;
      }
      itemIds[j] = itemIds[j + 1];
      variants[j] = variants[j + 1];
      starts[j] = starts[j + 1];
      vatPercents[j] = vatPercents[j + 1];
      vatRateIds[j] = vatRateIds[j + 1];
    }
    lines--;
    // the next line that is added starts empty
    for (final k in ['desc', 'qty', 'unit', 'price']) {
      fields['$k-$lines'].clear();
    }
    itemIds.removeLast();
    variants.removeLast();
    starts.removeLast();
    vatPercents.removeLast();
    vatRateIds.removeLast();
    _bump();
  }

  /// Whether the description of line [i] is open: always on a line of free text or with a problem, else as the person left it; a
  /// description they typed themselves is open until they close it.
  bool showsDescription(int i) {
    if (itemIds[i] == null || shown['desc-$i'] != null) return true;
    return starts[i].describes ?? fields['desc-$i'].text != (starts[i].description ?? _itemOf(itemIds[i]!)?.name);
  }

  /// What line [i] comes to at its price, as it is typed: before VAT where that is a price before VAT, else what is paid.
  int totalOf(int i, String locale) => switch (draft(locale).lines[i].amounts) {
    final a => isGross(i) ? a.grossCents : a.netCents,
  };

  /// Whether the person may write supplier articles here.
  bool offersRemembering = false;

  /// What line [i] says that the supplier's article does not; null where there is nothing to remember, or nobody to remember it for.
  /// Where the business charges no VAT an article holds what is paid: the price before VAT of an old line is not remembered.
  AgreedArticle? newTerms(int i, String locale) {
    final (itemId, supplier) = (itemIds[i], supplierId);
    if (!offersRemembering || itemId == null || supplier == null || !starts[i].articleRead) return null;
    if (!_chargesVat && asksVat(i)) return null;
    final offer = i < _unitOffers.length ? _unitOffers[i] : null;
    // an item that is not kept in stock has no article
    if (offer == null || offer.loading || offer.inventoryUnit == null) return null;
    final line = draft(locale).lines[i];
    final price = articlePriceOf(line);
    if (price == null) return null;
    final terms = starts[i].article;
    final articleUnit = terms?.purchaseUnit ?? offer.startUnit ?? offer.inventoryUnit;
    final differs = differsFromArticle(terms: terms, articleUnit: articleUnit, priceCents: price, unit: line.unit, orderCurrency: currency);
    if (!differs) return null;
    return (
      supplierId: supplier,
      itemId: itemId,
      itemName: _itemOf(itemId)?.name ?? line.description,
      unit: line.unit.isEmpty || line.unit == articleUnit ? null : line.unit,
      netPriceCents: price,
      currency: currency,
    );
  }

  /// What is to be remembered once the order is sent, and what the person does not want remembered.
  OrderAgreement agreement(String locale) => (
    articles: [
      for (var i = 0; i < lines; i++)
        if (starts[i].remembers) ?newTerms(i, locale),
    ],
    declined: {
      for (var i = 0; i < lines; i++)
        if (!starts[i].remembers) ?itemIds[i],
    },
  );

  /// Reads the supplier's articles for the lines of a stored order, so that they can say what is new; [declined] are the items the
  /// person did not want remembered.
  Future<void> readArticles(WidgetRef ref, Set<String> declined) async {
    final supplier = supplierId;
    if (supplier == null) return;
    for (final (i, itemId) in [...itemIds].indexed) {
      if (itemId == null) continue;
      try {
        final terms = await ref.read(supplierItemTermsProvider((workspaceId: workspaceId, supplierId: supplier, itemId: itemId)).future);
        if (_holds(i, itemId) && supplierId == supplier) starts[i] = starts[i].ofArticle(terms).remembering(on: !declined.contains(itemId));
      } on Object catch (e, st) {
        TraceLogger.instance.warn('money', 'the supplier article of an order line was not read', error: e, stackTrace: st);
      }
    }
  }
}
