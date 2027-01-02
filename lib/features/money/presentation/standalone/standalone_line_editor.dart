// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The editor of one itemised line of a quote, an order or an invoice: the fields a person types and chooses. What they
// hold is the line's form (`standalone_line_form.dart`).
import 'dart:async';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/field_pair.dart';
import '../../../../core/ui/kit/headed_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/invoice_goods.dart';
import '../../domain/invoice_services.dart';
import '../../domain/item_offer.dart';
import '../../domain/line_unit.dart';
import '../../providers/credit_providers.dart' show asksGoodsOrServiceProvider;
import '../../providers/item_variants_provider.dart';
import '../quotes/quote_text.dart' show quoteLineNetMinor;
import 'goods_unit_field.dart' show startGoodsLine;
import 'line_asks.dart';
import 'line_facts.dart';
import 'line_goods_field.dart';
import 'line_place_field.dart';
import 'line_pricing.dart';
import 'line_rate_field.dart';
import 'line_sells_field.dart';
import 'line_service_field.dart';
import 'line_table.dart';
import 'line_unit_field.dart';
import 'line_unit_text.dart';
import 'line_variant_field.dart';
import 'standalone_line_form.dart';

/// The editor of one line: a row of the table where there is room for it, a card otherwise. What the line has beyond the
/// row opens under it; a part that is still needed there opens it by itself.
class StandaloneLineEditor extends ConsumerWidget {
  const StandaloneLineEditor({
    super.key,
    required this.index,
    required this.form,
    required this.rates,
    required this.onChanged,
    required this.onRemove,
    this.enabled = true,
    this.goods = const [],
    this.services = const [],
    this.pieces = false,
    this.asksPlace = false,
    this.units = const [],
    this.workspaceId = '',
    this.pricing,
    this.priceFacts = const [],
    this.noVat,
    this.onNewService,
    this.number,
    this.day,
    this.dated = false,
    this.more,
    this.factsKey,
    this.onNextLine,
    this.customerCodes,
  });

  final int index;
  final StandaloneLineForm form;
  final List<VatRate> rates;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;
  final bool enabled;

  /// #4433 -- the items kept in stock a line may sell; none offers no choice.
  final List<InvoiceGoodsItem> goods;

  /// #4510 -- the services of the catalogue a line may be picked from; none offers no choice.
  final List<InvoiceService> services;

  /// Whether a line may name the pieces it sells (a standalone invoice; a quote names none).
  final bool pieces;

  /// Whether a line on a building says where that stands: on an invoice; a quote and an order keep no such place.
  final bool asksPlace;

  /// #4442 -- the business's own units a free line may also be sold in; none while the feature is off.
  final List<LineUnit> units;

  /// The business the line is sold by (the units and prices of an item are its stock's).
  final String workspaceId;

  /// The configured prices of the document's lines; null: none are asked for.
  final LinePricing? pricing;

  /// Where the line and its price come from, said in its opened part.
  final List<LineFact> priceFacts;

  /// The key of the place where [priceFacts] are said; null: none.
  final String? factsKey;

  /// Why the business charges no VAT, said in place of the rate; null when it charges it.
  final String? noVat;

  /// Makes a new service for the line; null for a person who may not, or while the catalogue is off.
  final NewLineService? onNewService;

  /// The number of the line, in the width the layout gives it and with what Enter in it does, and the arrows that move the
  /// line, for a document that numbers its lines; null: the lines carry none.
  final ({Widget Function(double width, VoidCallback? onEnter) field, Widget arrows})? number;

  /// The day the line is wanted by; null where the document has none for its lines.
  final Widget? day;

  /// Whether the days of the lines differ, so that each row shows its own.
  final bool dated;

  /// What the document adds to the opened part of a line (where its goods go, whether in parts); null: nothing.
  final Widget? more;

  /// Goes on to a new line, after Enter in the last field of the last one; null on every other line.
  final VoidCallback? onNextLine;

  /// What the document's customer calls each article, where the business keeps such codes: the article is then found in a
  /// list with a search. Null: it is chosen from the short list.
  final CodesByArticle? customerCodes;

  /// Whether the line still needs something of the opened part: the variant of its item, the pieces it sells, or what the
  /// server asked for.
  bool _needsMore(AppLocalizations l, WidgetRef ref, {required bool byPiece}) {
    final item = form.itemId;
    if (form.ask(l, StandaloneLineFact.item) != null || form.ask(l, StandaloneLineFact.variant) != null) return true;
    // an open question about the place of a building stands in the opened part
    if (_asksPlace && form.placeCountry != null && (!form.placeVatReviewed || placeAsks.any((fact) => form.ask(l, fact) != null))) return true;
    if (item == null) return false;
    if (byPiece && form.tags.text.trim().isEmpty) return true;
    return form.variantId == null &&
        (ref.watch(itemVariantsProvider((workspaceId: workspaceId, itemId: item))).value ?? const []).isNotEmpty; // empty-ok: an unread list asks for nothing
  }

  /// Whether this line says where its building stands, which matters to a business that charges VAT.
  bool get _asksPlace => asksPlace && noVat == null && form.onProperty;

  /// The names of what is set in the opened part, for the mark and the words of its button.
  List<String> _set(BuildContext context, AppLocalizations l) => [
    if (form.variantId != null) l.standaloneFieldVariant,
    if (form.tags.text.trim().isNotEmpty) l.standaloneInvoiceLinePieces,
    if (day != null && !dated && form.requestedOn != null) l.orderFieldRequestedOn,
    if (form.deliveryAddress != null) l.lineAddressField,
    if (form.policies.partialDelivery != null) l.lineMoreParts,
    if (form.policies.deliveryCharges != null) l.documentChargesTitle,
    if (_asksPlace && form.placeCountry != null) l.buildingPlaceCountry,
    if (form.gross && noVat == null) l.standaloneInvoiceLineGross,
    ?linePriceBase(context, form.baseQuantity),
    if (form.priced?.percent != null) for (final fact in priceFacts) fact.text,
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    form.offered = units;
    final l = context.l10n;
    final sold = goods.where((g) => g.id == form.itemId).firstOrNull;
    final byPiece = pieces && (sold?.byPiece ?? form.tags.text.isNotEmpty);
    final needed = _needsMore(l, ref, byPiece: byPiece);
    return LayoutBuilder(
      builder: (context, box) => ValueListenableBuilder(
        valueListenable: form.more,
        builder: (context, asked, _) {
          final open = asked ?? needed;
          final table = LineTable.of(
            context,
            box.maxWidth,
            numbered: number != null,
            dated: dated && day != null,
            taxed: noVat == null && rates.isNotEmpty,
          );
          // a line nobody began offers its choices at once
          final begins = !form.sells && form.description.text.trim().isEmpty;
          final under = [
            // no room for its column: under the text, so that the controls stay in the row
            if (table.oneRow && table.dated && !table.dayInRow)
              Align(alignment: AlignmentDirectional.centerStart, child: SizedBox(width: table.text, child: day)),
            if (begins) ..._choices(context, l, sold),
            ?_sells(ref, open: open),
            if (open) ..._details(context, l, sold, byPiece: byPiece, choices: !begins),
            if (form.priceProblem != null) _priceNote(),
            // a sentence has no room in the column of the unit
            if (table.rows) ?unitNotOfferedNote(context, form),
            if (open && !table.removeInRow && onRemove != null) _removeInWords(l),
          ];
          return table.rows ? _row(context, l, table, open: open, under: under) : _card(context, l, table, open: open, under: under);
        },
      ),
    );
  }

  /// The line as one row of [table], and [under] it what is open.
  Widget _row(BuildContext context, AppLocalizations l, LineTable table, {required bool open, required List<Widget> under}) {
    // why no VAT is charged is said once, above the table
    final rate = noVat == null ? _rate() : null;
    final end = _end(context, l, table, open: open);
    return Padding(
      key: ValueKey('standalone-line-$index'),
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeadedField(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: LineTable.gap,
              children: [
                if (number case final own? when table.numberLeads)
                  own.field(table.lead, null)
                else
                  SizedBox(width: table.lead, child: _level(Text('${index + 1}'))),
                Expanded(child: _description(l)),
                SizedBox(width: table.quantity, child: _quantity(l)),
                SizedBox(width: table.unit, child: _unit()),
                SizedBox(width: table.price, child: _price(l)),
                if (rate != null) SizedBox(width: table.rate, child: rate),
                if (table.dayInRow) SizedBox(width: table.day, child: day),
                SizedBox(width: table.total, child: _level(Semantics(label: l.quoteTotal, child: _total(context)))),
                if (table.oneRow) SizedBox(width: table.end, child: Row(mainAxisAlignment: MainAxisAlignment.end, children: end)),
              ],
            ),
          ),
          if (!table.oneRow)
            Padding(
              padding: const EdgeInsets.only(top: AppSpacing.sm),
              child: Row(children: [
                if (table.dated) Flexible(child: day!),
                if (number == null) const Spacer(),
                ...end,
              ]),
            ),
          if (under.isNotEmpty)
            Padding(
              padding: EdgeInsetsDirectional.only(start: table.lead + LineTable.gap, top: AppSpacing.sm),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: AppSpacing.sm, children: under),
            ),
        ],
      ),
    );
  }

  /// The line as a card: its number in the head, the fields in pairs, the total at the foot.
  Widget _card(BuildContext context, AppLocalizations l, LineTable table, {required bool open, required List<Widget> under}) {
    final rate = _rate();
    return Card(
      key: ValueKey('standalone-line-$index'),
      child: Padding(
        padding: AppSpacing.mdAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: AppSpacing.md,
          children: [
            Row(children: [
              if (number == null)
                Expanded(child: Text('${l.standaloneInvoiceLines} · ${index + 1}',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(color: Theme.of(context).colorScheme.primary))),
              ..._end(context, l, table, open: open, inCard: true),
            ]),
            _description(l),
            FieldPair(labels: (l.standaloneInvoiceLineQuantity, l.standaloneInvoiceLineUnit), first: _quantity(l), second: _unit()),
            if (rate == null)
              _price(l)
            else
              FieldPair(labels: (l.standaloneInvoiceLinePrice, l.standaloneInvoiceLineRate), first: _price(l), second: rate),
            if (dated) ?day,
            ...under,
            Wrap(alignment: WrapAlignment.spaceBetween, spacing: AppSpacing.md, children: [
              Text(l.quoteTotal, style: Theme.of(context).textTheme.labelLarge),
              _total(context),
            ]),
          ],
        ),
      ),
    );
  }

  /// [child], a plain text, on the line of the text in the fields beside it.
  Widget _level(Widget child) => Padding(padding: EdgeInsets.only(top: HeadedField.padding.top), child: child);

  /// The controls of the line: its arrows, with its number before them where that does not lead the row, what else it has,
  /// and its removal where that has room.
  List<Widget> _end(BuildContext context, AppLocalizations l, LineTable table, {required bool open, bool inCard = false}) {
    final set = _set(context, l);
    return [
      if (number case final own?)
        if (table.numberLeads)
          own.arrows
        else
          Expanded(
            child: Align(
              alignment: inCard ? AlignmentDirectional.topStart : AlignmentDirectional.topEnd,
              child: Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: own.field(table.number, onNextLine)), own.arrows]),
            ),
          ),
      IconButton(
        key: ValueKey('standalone-line-$index-more'),
        tooltip: open ? l.lineLess : (set.isEmpty ? l.lineMore : l.lineMoreSet(set.join(', '))),
        icon: Badge(
          key: ValueKey('standalone-line-$index-more-mark'),
          isLabelVisible: !open && set.isNotEmpty,
          child: Icon(open ? Icons.expand_less : Icons.expand_more),
        ),
        onPressed: () => form.more.value = !open,
      ),
      if (onRemove != null && table.removeInRow)
        IconButton(
          key: ValueKey('standalone-line-$index-remove'),
          tooltip: l.standaloneInvoiceRemoveLine,
          icon: const Icon(Icons.delete_outline),
          onPressed: enabled ? onRemove : null,
        ),
    ];
  }

  /// The removal of the line, in words, at the end of its opened part.
  Widget _removeInWords(AppLocalizations l) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: TextButton.icon(
      key: ValueKey('standalone-line-$index-remove'),
      icon: const Icon(Icons.delete_outline),
      label: Text(l.standaloneInvoiceRemoveLine),
      onPressed: enabled ? onRemove : null,
    ),
  );

  /// What the line comes to as entered; a dash while a part is missing.
  Widget _total(BuildContext context) {
    final format = appFormatOf(context);
    final minor = quoteLineNetMinor(form.toLine(context), format.currencyCode);
    return Text(
      minor == null ? '–' : format.money(minor, currency: format.currencyCode),
      key: ValueKey('standalone-line-$index-total'),
      textAlign: TextAlign.end,
      style: Theme.of(context).textTheme.bodyLarge,
    );
  }

  Widget _description(AppLocalizations l) => AppTextField(
    key: ValueKey('standalone-line-$index-description'),
    controller: form.description,
    focusNode: form.asking.nodes[StandaloneLineFact.description],
    error: form.ask(l, StandaloneLineFact.description),
    label: l.standaloneInvoiceLineDescription,
    enabled: enabled,
    onChanged: (_) => onChanged(),
  );

  Widget _quantity(AppLocalizations l) => AppTextField(
    key: ValueKey('standalone-line-$index-quantity'),
    controller: form.quantityField,
    focusNode: form.asking.nodes[StandaloneLineFact.quantity],
    error: form.ask(l, StandaloneLineFact.quantity),
    label: l.standaloneInvoiceLineQuantity,
    enabled: enabled,
    onChanged: (_) => onChanged(),
  );

  Widget _unit() => LineUnitField(key: ValueKey('standalone-line-$index-unit-field'), index: index, form: form, workspaceId: workspaceId, enabled: enabled, onChanged: onChanged, pricing: pricing);

  /// The unit price: the last field of a line a person types in, so Enter there goes on to a new line.
  Widget _price(AppLocalizations l) => AppTextField(
    key: ValueKey('standalone-line-$index-price'),
    controller: form.price,
    focusNode: form.asking.nodes[StandaloneLineFact.unitPrice],
    error: form.ask(l, StandaloneLineFact.unitPrice),
    label: l.standaloneInvoiceLinePrice,
    // said beside the price itself: the switch for it stands in the opened part of the line
    helper: form.gross && noVat == null ? l.standaloneInvoiceLineGrossMark : null,
    enabled: enabled,
    onSubmitted: switch (onNextLine) {
      final next? => (_) => next(),
      null => null,
    },
    onChanged: (_) {
      form.priceTyped();
      onChanged();
    },
  );

  /// The VAT rate, or why there is none; null where there is nothing to say.
  Widget? _rate() => noVat == null && rates.isEmpty
      ? null
      : LineRateField(key: ValueKey('standalone-line-$index-rate-field'), index: index, form: form, rates: rates, noVat: noVat, enabled: enabled, onChanged: onChanged);

  Widget _priceNote() => LinePriceNote(index: index, line: form, pricing: pricing, enabled: enabled);

  /// What the line sells: an item kept in stock or a service of the catalogue, where the business has them. An item that
  /// is not sold any more stays on the line that has it, which says so while the document can be changed.
  List<Widget> _choices(BuildContext context, AppLocalizations l, InvoiceGoodsItem? sold) {
    final sell = enabled ? (String? v) => _sell(context, l, v) : null;
    final offered = ItemOffer.toSell(goods);
    final gone = ItemOffer.leftSale(goods, form.itemId);
    final note = enabled && gone ? l.lineItemNotSold : null;
    final item = offered.isEmpty && form.itemId == null
        ? null
        : customerCodes != null
        ? LineGoodsField(
            key: ValueKey('standalone-line-$index-goods'),
            goods: offered,
            codes: customerCodes!,
            chosenId: form.itemId,
            chosenName: sold?.name ?? form.description.text,
            note: note,
            error: form.ask(l, StandaloneLineFact.item),
            onChosen: sell,
          )
        : AppDropdownField<String?>(
                key: ValueKey('standalone-line-$index-goods'),
                value: form.itemId,
                label: l.standaloneInvoiceLineGoods,
                error: form.ask(l, StandaloneLineFact.item),
                helper: note,
                items: [
                  (null, l.standaloneInvoiceLineNoGoods),
                  if (form.itemId != null && (gone || sold == null)) (form.itemId, sold?.name ?? form.description.text),
                  for (final g in offered) (g.id, g.name),
                ],
                onChanged: sell,
              );
    final service = (services.isNotEmpty || form.serviceId != null || onNewService != null) && form.itemId == null
        ? LineServiceField(key: ValueKey('standalone-line-$index-service-field'), index: index, form: form, services: services, enabled: enabled, onChanged: onChanged, pricing: pricing, onNew: onNewService)
        : null;
    return [
      if (item != null && service != null) FieldPair(first: service, second: item) else ?(item ?? service),
    ];
  }

  /// Makes the line sell the article [id], or nothing of the stock, in its sale unit and at its price.
  void _sell(BuildContext context, AppLocalizations l, String? id) {
    form.sell(goods.where((g) => g.id == id).firstOrNull);
    onChanged();
    if (id == null) return;
    final words = (workspaceId: workspaceId, locale: appFormatOf(context).locale, labelOf: (LineUnit u) => lineUnitName(l, code: u.code, label: u.label), pricing: pricing);
    unawaited(startGoodsLine(ProviderScope.containerOf(context), form, id, words, done: onChanged));
  }

  /// What a free line sells, where that is asked and the line is [open] or not answered. An answer opens the line, so that
  /// it stays in sight.
  Widget? _sells(WidgetRef ref, {required bool open}) => !(form.asksWhatItSells && ref.watch(asksGoodsOrServiceProvider)) || (!open && form.sellsAnswer != null)
      ? null
      : LineSellsField(
          key: ValueKey('standalone-line-$index-sells-field'),
          index: index,
          form: form,
          enabled: enabled,
          onChanged: () {
            form.more.value ??= true;
            onChanged();
          },
        );

  /// The opened part of the line. A change in it keeps it open, though nothing is missing any more.
  List<Widget> _details(BuildContext context, AppLocalizations l, InvoiceGoodsItem? sold, {required bool byPiece, required bool choices}) {
    void changed() {
      form.more.value ??= true;
      onChanged();
    }

    return [
      if (choices) ..._choices(context, l, sold),
      if (form.itemId != null) LineVariantField(key: ValueKey('standalone-line-$index-variant-field'), index: index, workspaceId: workspaceId, form: form, enabled: enabled, onChanged: changed, pricing: pricing),
      if (_asksPlace) LinePlaceField(key: ValueKey('standalone-line-$index-place-field'), index: index, form: form, enabled: enabled, onChanged: changed),
      if (!dated) ?day,
      ?more,
      if (byPiece)
        AppTextField(
          key: ValueKey('standalone-line-$index-pieces'),
          controller: form.tags,
          label: l.standaloneInvoiceLinePieces,
          helper: l.standaloneInvoiceLinePiecesHint,
          enabled: enabled,
          onChanged: (_) => changed(),
        ),
      // without VAT a price is the same with it and before it
      if (noVat == null) SwitchListTile(
        key: ValueKey('standalone-line-$index-gross'),
        contentPadding: EdgeInsets.zero,
        title: Text(l.standaloneInvoiceLineGross),
        value: form.gross,
        onChanged: enabled
            ? (v) {
                form
                  ..gross = v
                  ..priceTyped();
                changed();
              }
            : null,
      ),
      if (linePriceBase(context, form.baseQuantity) case final said?) Text(said),
      if (priceFacts.isNotEmpty) LineFactsArea(key: factsKey == null ? null : ValueKey(factsKey!), facts: priceFacts),
      if (form.priceProblem == null) _priceNote(),
    ];
  }
}
