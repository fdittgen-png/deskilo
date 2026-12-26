// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The article a line of a quote or an order sells, found by its name or by what the document's customer calls it.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/form_kit.dart';
import '../../domain/invoice_goods.dart';
import 'list_field_face.dart';

/// The codes in use of the document's customer, by the article they stand for.
typedef CodesByArticle = Map<String, List<String>>;

/// [name] with the customer's [codes] beside it.
String _named(String name, List<String>? codes) => [name, ...?codes].join(' · ');

/// The article of line [index]: a field that opens the list of [goods] with a search in it.
class LineGoodsField extends StatelessWidget {
  const LineGoodsField({
    super.key,
    required this.goods,
    required this.codes,
    required this.chosenId,
    required this.chosenName,
    required this.onChosen,
    this.error,
    this.note,
  });

  final List<InvoiceGoodsItem> goods;
  final CodesByArticle codes;
  final String? chosenId;

  /// What the line calls its article, for one that is no longer on offer.
  final String chosenName;

  /// Called with the article chosen, or null for none; null: nothing can be chosen now.
  final ValueChanged<String?>? onChosen;
  final String? error;

  /// What is to be known of the article chosen (that it is no longer sold); null for nothing.
  final String? note;

  /// Opens the list and hands the answer on.
  Future<void> _choose(BuildContext context) async {
    final picked = await showTask<({String? id})>(
      context,
      size: TaskSize.short,
      builder: (_) => LineGoodsList(goods: goods, codes: codes, chosenId: chosenId),
    );
    if (picked != null && picked.id != chosenId && context.mounted) onChosen?.call(picked.id);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final id = chosenId;
    final known = goods.where((g) => g.id == id).firstOrNull;
    return ListFieldFace(
      label: l10n.standaloneInvoiceLineGoods,
      hint: l10n.standaloneInvoiceLineNoGoods,
      text: id == null ? null : _named(known?.name ?? chosenName, codes[id]),
      error: error,
      helper: note,
      // recorder-key-exempt: the field around it carries the key
      onTap: onChosen == null ? null : () => unawaited(_choose(context)),
    );
  }
}

/// The open list: the search, "nothing from stock", and the articles, each with the customer's codes under its name.
class LineGoodsList extends StatefulWidget {
  const LineGoodsList({super.key, required this.goods, required this.codes, required this.chosenId});

  final List<InvoiceGoodsItem> goods;
  final CodesByArticle codes;
  final String? chosenId;

  @override
  State<LineGoodsList> createState() => _LineGoodsListState();
}

class _LineGoodsListState extends State<LineGoodsList> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The articles whose name or one of whose codes holds what is searched, whatever the accents.
  List<InvoiceGoodsItem> get _found {
    final wanted = foldForSearch(_search.text.trim());
    return [
      for (final g in widget.goods)
        if (wanted.isEmpty || [g.name, ...?widget.codes[g.id]].any((t) => foldForSearch(t).contains(wanted))) g,
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final found = _found;
    return SafeArea(
      child: Padding(
        // the list stays above the keyboard while something is searched
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(left: AppSpacing.md, top: AppSpacing.md, right: AppSpacing.md),
              child: AppTextField(
                key: const ValueKey('line-goods-search'),
                controller: _search,
                label: l10n.customerCodeSearch,
                onChanged: (_) {
                  // a search is no work to lose: leaving the list never asks about it
                  TaskSession.maybeOf(context)?.completed();
                  setState(() {});
                },
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    key: const ValueKey('line-goods-none'),
                    title: Text(l10n.standaloneInvoiceLineNoGoods),
                    selected: widget.chosenId == null,
                    onTap: () => Navigator.of(context).pop((id: null)),
                  ),
                  for (final g in found)
                    ListTile(
                      key: ValueKey('line-goods-${g.id}'),
                      title: Text(g.name),
                      subtitle: switch (widget.codes[g.id]) {
                        final codes? => Text(codes.join(' · ')),
                        null => null,
                      },
                      selected: g.id == widget.chosenId,
                      onTap: () => Navigator.of(context).pop((id: g.id)),
                    ),
                  if (found.isEmpty) Padding(padding: AppSpacing.mdAll, child: Text(l10n.customerCodeSearchNone)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
