// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Choose items: what is on sale at the till, in one list with one save. A tick is an item on sale. Only the person changes a
// tick: an item somebody took off sale stands there without one and says so.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/item_price.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/text/collation.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/kit/search_field.dart';
import '../../../core/ui/kit/select_row.dart';
import '../domain/stock_config.dart';
import '../providers/stock_providers.dart' show itemsOnSaleProvider;
import 'stock_config_text.dart';

/// How many items the list shows before it can be searched.
const _searchFrom = 10;

/// The list of what is on sale at the till.
abstract final class ChooseItems {
  /// Opens the choice of what [workspaceId] has on sale. [page] is the page of the till's layout it was opened from: the list
  /// then says where a ticked item is found. [onLayout] opens the till's layout, for who may change it. True when it was saved.
  static Future<bool> open(BuildContext context, WidgetRef ref, {required String workspaceId, String? page, VoidCallback? onLayout}) async {
    final port = ref.read(itemsOnSaleProvider);
    final items = await guardRead<List<SaleItem>?>(
      domain: 'stock',
      message: 'the items on sale were not read',
      read: () => port.items(workspaceId),
      fallback: (_) => null,
    );
    if (!context.mounted) return false;
    if (items == null) {
      AppSnack.error(context, context.l10n.stockReadFailed);
      return false;
    }
    final choice = _Choice(items);
    final l10n = context.l10n;
    return showScopedFormSheet(context, (ref) {
      return AppFormSheet(
        title: l10n.tillChooseItems,
        submitLabel: l10n.commonSave,
        submitKey: const ValueKey('choose-items-save'),
        onSubmit: () async {
          final changes = choice.changes;
          if (changes.isEmpty) return null;
          try {
            await port.save(workspaceId, changes, choice.request(changes));
          } on StockConfigFailure catch (e, st) {
            TraceLogger.instance.warn('stock', 'the items on sale were not saved', error: e, stackTrace: st);
            if (e is! StockConfigStale) return stockProblemText(l10n, e);
            choice.items = await port.items(workspaceId);
            return l10n.chooseItemsStale;
          }
          await savedTo(ref, const ['services']);
          return null;
        },
        builder: (context, refresh) => _fields(context, choice, refresh, page: page, onLayout: onLayout),
      );
    });
  }
}

/// What the person has ticked and unticked so far, over the items as they were last read.
class _Choice {
  _Choice(this.items);

  List<SaleItem> items;
  final Map<String, bool> _wanted = {};
  String search = '';
  ({String said, String request})? _sent;

  /// The items the list offers.
  List<SaleItem> get offered => [for (final i in items) if (i.offered) i];

  /// The offered items the search finds.
  List<SaleItem> get shown => [for (final i in offered) if (foldForSearch(i.name).contains(foldForSearch(search.trim()))) i];

  /// Whether [item] is ticked.
  bool ticked(SaleItem item) => _wanted[item.id] ?? item.sellable;

  /// Ticks or unticks [item].
  void tick(SaleItem item, {required bool on}) => _wanted[item.id] = on;

  /// What differs from the items as read.
  List<SaleChange> get changes => saleChanges(items, _wanted);

  /// The request [changes] are sent under: the one of before while they are the same, so that a lost answer is not a second
  /// change.
  String request(List<SaleChange> changes) {
    final said = '$changes';
    final sent = _sent?.said == said ? _sent! : (said: said, request: newRequestId());
    _sent = sent;
    return sent.request;
  }
}

/// The words over the list, the search of a long list, and a line for each item.
List<Widget> _fields(BuildContext context, _Choice choice, VoidCallback refresh, {String? page, VoidCallback? onLayout}) {
  final l10n = context.l10n;
  final money = appFormatOf(context);
  final offered = choice.offered;
  final shown = choice.shown;
  return [
    Text(page == null ? l10n.chooseItemsIntro : l10n.chooseItemsFromPage(page), key: const ValueKey('choose-items-intro')),
    if (page != null && onLayout != null)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton(
          key: const ValueKey('choose-items-layout'),
          onPressed: () {
            Navigator.of(context).pop(false);
            onLayout();
          },
          child: Text(l10n.chooseItemsLayout),
        ),
      ),
    const FormGap(),
    if (offered.length > _searchFrom) ...[
      AppSearchField(
        fieldKey: const ValueKey('choose-items-search'),
        label: l10n.chooseItemsSearch,
        onChanged: (text) {
          choice.search = text;
          refresh();
        },
      ),
      const FormGap(),
    ],
    if (offered.isEmpty) Text(l10n.chooseItemsNone, key: const ValueKey('choose-items-none')),
    if (offered.isNotEmpty && shown.isEmpty) Text(l10n.chooseItemsNoMatch, key: const ValueKey('choose-items-no-match')),
    for (final item in shown)
      SelectRow(
        key: ValueKey('choose-items-${item.id}'),
        selected: choice.ticked(item),
        onChanged: (on) {
          choice.tick(item, on: on);
          refresh();
        },
        title: item.name,
        caption: choice.ticked(item) && !item.hasVariants
            ? null
            : Text([
                if (!choice.ticked(item)) l10n.chooseItemsNotOnSale,
                if (item.hasVariants) l10n.chooseItemsVariants,
              ].join(' · ')),
        amount: ItemPrice.cell(l10n, item.priceCents, money.money),
      ),
  ];
}
