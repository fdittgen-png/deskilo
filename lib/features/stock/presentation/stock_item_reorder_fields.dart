// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When an item is ordered again, in the form for goods: the point and the quantity of each site. A new item takes what its
// group proposes for the only site there is, or for the one a person chooses; what is typed is never written over.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_item_save.dart';
import '../domain/item_groups.dart';
import '../domain/stock_config.dart';
import '../domain/stock_reorder.dart';
import '../domain/stock_sites.dart';
import 'stock_config_text.dart';
import 'stock_item_group_draft.dart';
import 'stock_quantity_field.dart';

/// One value of a site: its field, and the text the form itself put there last; another one is the person's own.
class _Value {
  _Value(this.parameter, this.put) : field = TextEditingController(text: put);

  final ItemGroupParam parameter;
  final TextEditingController field;
  String put;

  /// Whether a person typed here.
  bool get typed => field.text != put;

  /// Puts [text] into the field as the form's own.
  void fill(String text) {
    put = text;
    if (field.text != text) field.text = text;
  }
}

/// The two values of one site. [stored] is what was read of it; null while it has no point.
class _Site {
  _Site(this.id, this.stored, {required this.follows, required String point, required String value})
    : point = _Value(ItemGroupParam.reorderPointDefault, point),
      value = _Value(ItemGroupParam.reorderQuantityDefault, value);

  final String id;
  final StockReorderValues? stored;

  /// Whether the group's values fill it.
  final bool follows;
  final _Value point;
  final _Value value;
}

/// The reorder points of one open form.
class StockItemReorderDraft {
  StockItemReorderDraft(this.save, this.places, this.format, {required this.unit, this.group, this.unread}) {
    _start();
  }

  final StockItemSave save;

  /// The places of the business; the first level of them are its sites.
  final List<StockPlaceConfig> Function() places;
  final AppFormat format;

  /// The unit the stock is counted in, which these quantities are in.
  final String Function() unit;
  final StockItemGroupDraft? group;

  /// Why the stored points are not known; null when they are.
  Object? unread;
  final Map<String, _Site> _sites = {};

  /// The sites of the business.
  List<StockPlaceConfig> get sites => [for (final p in stockRealPlaces(places())) if (p.parentId == null) p];

  /// The sites without a point yet that a person may choose.
  List<StockPlaceConfig> get open => [for (final s in sites) if (!_sites.containsKey(s.id)) s];

  /// Shows what is stored, and of an item without a point the only site there is.
  void _start() {
    final stored = reorderValuesOf(save.reorder!.points);
    for (final e in stored.entries) {
      _sites[e.key] = _Site(e.key, e.value, follows: false, point: _shown(e.value.point), value: _shown(e.value.value));
    }
    if (sites.length == 1 && stored.isEmpty && unread == null) choose(sites.single.id, follows: save.itemId == null);
  }

  /// The exact [text] as this person reads quantities; empty for none.
  String _shown(String text) => switch (ExactQuantity.tryParse(text).value) { final q? => format.quantity(q, grouped: false), null => '' };

  /// Opens the fields of [site], which the group's values fill where it [follows].
  void choose(String site, {bool follows = true}) {
    _sites[site] = _Site(site, null, follows: follows, point: '', value: '');
    sync();
  }

  /// What the group proposes for [parameter], as its field shows it; null for none, and while the item is counted in another
  /// unit than its group, because the number would mean something else.
  ({String text, String group})? proposed(ItemGroupParam parameter) {
    final unitOf = group?.given(ItemGroupParam.inventoryUnit.wire)?.value;
    final given = group?.given(parameter.wire);
    final text = given == null || (unitOf != null && unitOf != unit()) ? '' : _shown('${given.value}');
    return text.isEmpty ? null : (text: text, group: given!.group);
  }

  /// Lets every value nobody typed follow the group; one that left with its group leaves the field too.
  void sync() {
    for (final s in _sites.values.where((s) => s.follows)) {
      for (final v in [s.point, s.value]) {
        if (!v.typed) v.fill(proposed(v.parameter)?.text ?? '');
      }
    }
  }

  /// The exact text of what stands in [v]; what is no quantity stays as typed, for the check to refuse.
  String _exact(_Value v) => stockQuantityOrNull(v.field.text, locale: format.locale)?.text ?? v.field.text.trim();

  /// What a save sends of each site: one without a point where nothing is typed is left out.
  Map<String, StockReorderValues> get values => {
    for (final s in _sites.values)
      if (s.stored != null || s.point.field.text.trim().isNotEmpty || s.value.field.text.trim().isNotEmpty)
        s.id: (point: _exact(s.point), value: _exact(s.value), upTo: s.stored?.upTo ?? false, active: s.stored?.active ?? true),
  };

  /// The mistakes, each under its field.
  FieldErrors validate(AppLocalizations l10n) => {
    for (final MapEntry(key: site, :value) in values.entries)
      for (final e in checkReorderPoint(point: value.point, value: value.value, upTo: value.upTo).entries)
        '${e.key == reorderFieldPoint ? 'point' : 'quantity'}.$site': stockRefusalText(l10n, e.value),
  };

  /// Reads the stored points again after they could not be read.
  Future<void> readAgain() async {
    if (!await save.readReorder()) return;
    unread = null;
    _start();
  }

  /// Lets the fields go.
  void dispose() {
    for (final s in _sites.values) {
      s.point.field.dispose();
      s.value.field.dispose();
    }
  }
}

/// The fields of the reorder points, under "I keep this".
class StockItemReorderFields extends StatelessWidget {
  const StockItemReorderFields({required this.draft, required this.separator, required this.enabled, required this.refresh, super.key});

  final StockItemReorderDraft draft;

  /// What stands between the parts of an address.
  final String separator;
  final bool enabled;
  final VoidCallback refresh;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    if (draft.unread case final error?) {
      return ReadFailureBanner(
        key: const ValueKey('stock-item-form-reorder-unread'),
        error: error,
        onRetry: () async {
          await draft.readAgain();
          refresh();
        },
      );
    }
    final named = {for (final s in draft.sites) s.id: stockAddress(s, separator)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in draft._sites.values) ...[
          const FormGap(),
          if (draft.sites.length > 1) Text(l10n.labelWithValue(l10n.stockReorderPointSite, named[s.id] ?? '–'), style: Theme.of(context).textTheme.titleSmall),
          _field(context, s, s.point, l10n.stockReorderPointLevel(draft.unit())),
          const FormGap.small(),
          _field(context, s, s.value, l10n.stockReorderPointValue),
        ],
        if (draft.sites.length > 1 && draft.open.isNotEmpty) ...[
          const FormGap(),
          AppDropdownField<String>(
            key: ValueKey('stock-item-form-reorder-site-${draft._sites.length}'),
            label: l10n.labelWithValue(l10n.stockReorderPointTitle, l10n.stockReorderPointSite),
            items: [for (final s in draft.open) (s.id, named[s.id]!)],
            onChanged: !enabled
                ? null
                : (site) {
                    if (site != null) draft.choose(site);
                    refresh();
                  },
          ),
        ],
      ],
    );
  }

  /// The field of [v] at [site] with where its value comes from, and the group's value to take where another one stands there.
  Widget _field(BuildContext context, _Site site, _Value v, String label) {
    final l10n = context.l10n;
    final isPoint = v.parameter == ItemGroupParam.reorderPointDefault;
    final name = isPoint ? 'point' : 'quantity';
    final proposal = draft.proposed(v.parameter);
    final same = proposal != null && v.field.text == proposal.text;
    final now = draft.save.reorder!.points[site.id];
    // somebody else changed the point since the form was opened: what is stored now stands under what is typed here
    final moved = now != null && site.stored != null && reorderValuesOf({site.id: now})[site.id] != site.stored;
    final upTo = site.stored?.upTo ?? false;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        StockQuantityField(
          key: ValueKey('stock-item-form-reorder-$name-${site.id}'),
          controller: v.field,
          fieldKey: '$name.${site.id}',
          label: label,
          suffixText: draft.unit(),
          enabled: enabled,
          helper: isPoint
              ? moved
                    ? l10n.stockItemReorderNow(draft.format.quantity(now.reorderPoint))
                    : l10n.stockItemReorderHelp
              : upTo
              ? l10n.stockReorderPointModeTarget
              : null,
          onChanged: (_) => refresh(),
        ),
        if (proposal != null && v.field.text.isNotEmpty)
          Text(same ? l10n.itemGroupFrom(proposal.group) : l10n.itemGroupOwn, key: ValueKey('stock-item-form-reorder-$name-from'), style: Theme.of(context).textTheme.bodySmall),
        if (proposal != null && !same && enabled && !upTo)
          TextButton(
            key: ValueKey('stock-item-form-reorder-$name-use'),
            onPressed: () {
              v.fill(proposal.text);
              refresh();
            },
            child: Text(l10n.stockItemPriceUse(proposal.text)),
          ),
      ],
    );
  }
}
