// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of what an item is made of. What the server refuses stands at the line it names; when somebody else saved
// meanwhile, what was typed stays until the person asks for theirs.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/sent_requests.dart';
import '../../../core/format/decimal_input.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/line_unit.dart';
import '../../money/providers/pickable_units_provider.dart';
import '../application/stock_reads.dart';
import '../domain/item_composition.dart';
import '../domain/stock_config.dart';
import '../domain/stock_page.dart';
import '../domain/stock_registry.dart';
import '../domain/stock_variants.dart';
import '../providers/item_composition_providers.dart';
import '../providers/stock_providers.dart';
import 'item_composition_text.dart';
import 'stock_config_text.dart';
import 'stock_move_sheets.dart' show StockPickField;
import 'stock_place_text.dart';
import 'stock_quantity_field.dart';

/// Whose components the form writes: the whole item's, or those of a [variant], as they were [read]. [fallsBack]: a variant
/// without components of its own is made as the whole item is.
typedef CompositionTarget = ({StockVariant? variant, ItemComposition? read, bool fallsBack});

/// Opens the components of [item] that [target] names; true when they were saved.
Future<bool> showItemCompositionSheet(
  BuildContext context,
  WidgetRef ref, {
  required String workspaceId,
  required StockRegistryRow item,
  required CompositionTarget target,
}) async {
  final items = await guardRead<List<StockItem>?>(
    domain: 'stock',
    message: 'the items could not be read for the components',
    read: () => ref.read(stockItemsProvider(workspaceId).future),
    fallback: (_) => null,
  );
  if (!context.mounted) return false;
  if (items == null) {
    AppSnack.error(context, context.l10n.stockReadFailed);
    return false;
  }
  final draft = _CompositionDraft(ref, workspaceId, item, target, items, appFormatOf(context).locale);
  await draft.start(target.read);
  if (!context.mounted) {
    draft.dispose();
    return false;
  }
  final l10n = context.l10n;
  return showAppFormSheet(
    context,
    AppFormSheet(
      title: [l10n.itemCompositionTitle, ?target.variant?.label].join(' · '),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('item-composition-save'),
      onDispose: draft.dispose,
      validate: () => draft.validate(l10n),
      onSubmit: () => draft.save(context),
      refusedFields: () => draft.refused,
      remedy: () => !draft.stale
          ? null
          : (label: l10n.itemCompositionReadAgain, key: const ValueKey('item-composition-read-again'), run: () => draft.readAgain(l10n)),
      builder: draft.build,
    ),
  );
}

/// One component in the form, with the variants and the units its item offers.
class _PartRow {
  _PartRow(this.id, {this.itemId, this.itemName, this.variantId, this.variantLabel, this.unit = '', String quantity = '', String waste = '0'})
    : savedVariantId = variantId,
      quantity = TextEditingController(text: quantity),
      waste = TextEditingController(text: waste);

  /// Names the row while others come and go.
  final int id;
  String? itemId;

  /// The name it was saved with, for an item no longer offered.
  final String? itemName;
  String? variantId;

  /// The variant it was saved with and its label, for one no longer offered.
  final String? savedVariantId;
  final String? variantLabel;
  String unit;
  final TextEditingController quantity;
  final TextEditingController waste;
  List<StockVariant> variants = const [];
  List<String> units = const [];

  /// The variants to choose from, the chosen one always among them.
  List<(String, String)> get variantChoices => [
    for (final v in variants) (v.id!, v.label),
    if (variantId case final id? when !variants.any((v) => v.id == id)) (id, (id == savedVariantId ? variantLabel : null) ?? id),
  ];

  /// Lets the typed amounts go.
  void dispose() {
    quantity.dispose();
    waste.dispose();
  }
}

/// The components while they are typed, and their saving.
class _CompositionDraft {
  _CompositionDraft(this.ref, this.workspaceId, this.item, this.target, this.items, this.locale);

  final WidgetRef ref;
  final String workspaceId;
  final StockRegistryRow item;
  final CompositionTarget target;
  final List<StockItem> items;
  final String locale;

  final List<_PartRow> rows = [];
  final List<_PartRow> _gone = [];
  int _next = 0;
  int _revision = 0;
  bool _hadParts = false;

  /// The request id of each content that was sent. The same content asks again under its id, so a save whose answer got lost
  /// is written once; other content is another request, which the server refuses as stale when the first had arrived.
  final Map<String, String> _requestIds = {};

  /// What the server refused, by the field it named.
  FieldErrors refused = const {};

  /// Whether somebody else saved since the components were read.
  bool stale = false;

  /// Lets every typed amount go.
  void dispose() {
    for (final r in [...rows, ..._gone]) {
      r.dispose();
    }
  }

  /// Fills the form with what was [read]; an empty line where nothing was saved.
  Future<void> start(ItemComposition? read) async {
    _gone.addAll(rows);
    rows.clear();
    _revision = read?.revision ?? 0;
    final parts = read?.parts ?? const <CompositionPart>[];
    _hadParts = parts.isNotEmpty;
    String typed(ExactQuantity q) => q.text.replaceAll('.', decimalSeparatorOf(locale));
    for (final p in parts) {
      final row = _PartRow(_next++, itemId: p.itemId, itemName: p.itemName, variantId: p.variantId, variantLabel: p.variantLabel, unit: p.unit, quantity: typed(p.quantity), waste: typed(p.wastePercent));
      rows.add(row);
      await _offer(row);
    }
    if (rows.isEmpty) rows.add(_PartRow(_next++));
  }

  /// Reads the variants and the units the row's item has, each on its own: without the units its own unit is offered, without
  /// the variants the server decides.
  Future<void> _offer(_PartRow row) async {
    final id = row.itemId!;
    final own = items.where((i) => i.id == id).firstOrNull?.unit;
    final units = ref.read(itemOrderUnitsProvider((workspaceId: workspaceId, itemId: id, supplierId: null)).future);
    final (offered, variants) = await (
      guardRead(
        domain: 'stock',
        message: 'the units of a component could not be read',
        read: () async => [for (final u in (await units)?.units ?? const <LineUnit>[]) u.code], // empty-ok: its own unit is offered
        fallback: (_) => const <String>[],
      ),
      guardRead(
        domain: 'stock',
        message: 'the variants of a component could not be read',
        read: () => StockReads(ref.read(stockConfigCommandsProvider)).activeVariants(workspaceId, id),
        fallback: (_) => const <StockVariant>[],
      ),
    ).wait;
    if (row.itemId != id) return; // another item was chosen meanwhile
    row.variants = variants;
    if (row.unit.isEmpty) row.unit = own ?? '';
    row.units = {if (row.unit.isNotEmpty) row.unit, ?own, ...offered}.toList();
  }

  List<CompositionPartDraft> get _parts => [
    for (final r in rows)
      CompositionPartDraft(
        itemId: r.itemId,
        variantId: r.variantId,
        quantity: stockQuantityOrNull(r.quantity.text, locale: locale),
        unit: r.unit,
        wastePercent: r.waste.text.trim().isEmpty ? ExactQuantity.zero : stockQuantityOrNull(r.waste.text, locale: locale),
      ),
  ];

  /// What can be refused before the server is asked.
  FieldErrors validate(AppLocalizations l10n) => {
    for (final e in checkComposition(item.itemId, _parts).entries) e.key: compositionReasonText(l10n, e.value),
    for (final (n, r) in rows.indexed)
      if (r.variants.isNotEmpty && r.variantId == null) 'parts[$n].variant_id': compositionReasonText(l10n, StockRefusal.variantRequired),
  };

  /// The field of the form a refusal of [field] stands at; null when it is about no line. Variants that could not be read are
  /// asked for once more; a line without the field says it at its component.
  Future<String?> _fieldOf(String field) async {
    final line = RegExp(r'^parts\[(\d+)\]').firstMatch(field);
    final n = line == null ? null : int.parse(line.group(1)!);
    if (n == null || n >= rows.length) return null;
    final name = field.substring(line!.end);
    if (name == '.variant_id' && rows[n].variantChoices.isEmpty) await _offer(rows[n]);
    final shown = {'.quantity', '.unit', '.waste_percent', if (rows[n].variantChoices.isNotEmpty) '.variant_id'};
    return shown.contains(name) ? field : 'parts[$n].item_id';
  }

  /// Saves the next revision; null when it is done, else why not.
  Future<String?> save(BuildContext context) async {
    refused = const {};
    stale = false;
    final parts = _parts;
    final id = _requestIds.putIfAbsent(jsonEncode([_revision, for (final p in parts) p.toJson()]), newRequestId);
    try {
      await sentRequests.send(
        id,
        () => ref.read(itemCompositionsProvider).save(
          workspaceId,
          itemId: item.itemId,
          variantId: target.variant?.id,
          expectedRevision: _revision,
          requestId: id,
          parts: parts,
        ),
      );
      if (context.mounted) await savedTo(ref, const ['item_compositions']);
      return null;
    } on StockConfigRefused catch (e, stack) {
      TraceLogger.instance.warn('stock', 'a composition was refused: ${e.field}: ${e.reason}', error: e, stackTrace: stack);
      final at = await _fieldOf(e.field);
      if (!context.mounted) return e.field;
      final words = compositionRefusalText(context, e);
      if (at != null) refused = {at: words};
      return words;
    } on Object catch (e, stack) {
      TraceLogger.instance.warn('stock', 'a composition was not saved', error: e, stackTrace: stack);
      stale = e is StockConfigStale;
      if (!context.mounted) return '$e';
      return stale ? context.l10n.itemCompositionStale : stockProblemText(context.l10n, e);
    }
  }

  /// Shows what somebody else saved instead of what was typed; answers why not when it cannot be read.
  Future<String?> readAgain(AppLocalizations l10n) async {
    final read = await guardRead<List<ItemComposition>?>(
      domain: 'stock',
      message: 'the components could not be read again',
      read: () => ref.read(itemCompositionsProvider).compositions(workspaceId, item.itemId),
      fallback: (_) => null,
    );
    if (read == null) return l10n.stockReadFailed;
    await start(read.where((c) => c.variantId == target.variant?.id).firstOrNull);
    stale = false;
    return null;
  }

  /// The lines of the form.
  List<Widget> build(BuildContext context, VoidCallback refresh) {
    final l10n = context.l10n;
    return [
      Text(l10n.itemCompositionPer(stockUnitWord(l10n, item.unit))),
      const FormGap(),
      for (final (n, r) in rows.indexed) ..._line(context, n, r, refresh),
      if (rows.isEmpty) ...[
        Text(target.fallsBack ? l10n.itemCompositionAsItem : l10n.itemCompositionEmptied, key: const ValueKey('item-composition-emptied')),
        const FormGap(),
      ],
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: OutlinedButton.icon(
          key: const ValueKey('item-composition-add'),
          icon: const Icon(Icons.add),
          label: Text(l10n.itemCompositionAdd),
          onPressed: () {
            rows.add(_PartRow(_next++));
            refresh();
          },
        ),
      ),
    ];
  }

  /// The fields of the component [r], number [n].
  List<Widget> _line(BuildContext context, int n, _PartRow r, VoidCallback refresh) {
    final l10n = context.l10n;
    final at = 'parts[$n]';
    return [
      Column(
        key: ValueKey('item-composition-row-${r.id}'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StockPickField(
            keyName: '$at.item_id',
            label: l10n.itemCompositionPart,
            value: r.itemId,
            options: [
              for (final i in items)
                if (i.id != item.itemId && (i.active || i.id == r.itemId)) (i.id, i.name),
              if (r.itemId != null && !items.any((i) => i.id == r.itemId)) (r.itemId!, r.itemName ?? r.itemId!),
            ],
            onPicked: (id) async {
              if (id == null || id == r.itemId) return;
              r
                ..itemId = id
                ..variantId = null
                ..unit = '';
              await _offer(r);
              if (context.mounted) refresh();
            },
          ),
          if (r.variantChoices.isNotEmpty) ...[
            const FormGap(),
            StockPickField(
              keyName: '$at.variant_id',
              label: l10n.stockPutAwayVariant,
              value: r.variantId,
              options: r.variantChoices,
              onPicked: (id) {
                r.variantId = id;
                refresh();
              },
            ),
          ],
          const FormGap(),
          StockQuantityField(controller: r.quantity, label: l10n.standaloneInvoiceLineQuantity, fieldKey: '$at.quantity'),
          const FormGap(),
          StockPickField(
            keyName: '$at.unit',
            label: l10n.standaloneInvoiceLineUnit,
            value: r.unit.isEmpty ? null : r.unit,
            options: [for (final u in r.units) (u, stockUnitWord(l10n, u))],
            onPicked: (u) {
              r.unit = u ?? '';
              refresh();
            },
          ),
          const FormGap(),
          StockQuantityField(controller: r.waste, label: l10n.itemCompositionWaste, fieldKey: '$at.waste_percent'),
          if (rows.length > 1 || _hadParts)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                key: ValueKey('item-composition-remove-$n'),
                icon: const Icon(Icons.delete_outline),
                label: Text(l10n.itemCompositionRemove),
                onPressed: () {
                  _gone.add(r);
                  rows.remove(r);
                  refresh();
                },
              ),
            ),
          const SizedBox(height: AppSpacing.lg),
        ],
      ),
    ];
  }
}
