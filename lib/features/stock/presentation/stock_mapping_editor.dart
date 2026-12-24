// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The articles of an item at its suppliers: the list, and the way into the form of each.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/read_task.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/async_read_body.dart';
import '../application/stock_reads.dart';
import '../domain/stock_variants.dart';
import '../providers/stock_item_providers.dart' show stockItemMappingsProvider;
import 'stock_mapping_form.dart';

/// The supplier articles of [itemId], each opening its editor; one is added
/// from the button.
Future<void> showStockMappings(
  BuildContext context, {
  required String workspaceId,
  required String itemId,
  required String itemName,
}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => _MappingsSheet(workspaceId: workspaceId, itemId: itemId, itemName: itemName),
);

/// The articles of one item as the item's page reads them too, so a saved one is in both when its editor closes.
class _MappingsSheet extends ConsumerWidget {
  const _MappingsSheet({required this.workspaceId, required this.itemId, required this.itemName});

  final String workspaceId;
  final String itemId;
  final String itemName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final provider = stockItemMappingsProvider((workspaceId: workspaceId, itemId: itemId));
    ref.listen(provider, (_, next) {
      if (next.error case final error? when !next.isLoading) {
        TraceLogger.instance.warn('stock', 'the supplier articles could not be read', error: error, stackTrace: next.stackTrace);
      }
    });
    final read = ref.watch(provider).settledRead;
    return ReadTaskFrame(
      title: l10n.stockMappingsTitle(itemName),
      child: switch (read) {
        AsyncError(:final error) => ReadFailureBanner(
          key: const ValueKey('stock-mappings-failed'),
          error: error,
          onRetry: () => ref.invalidate(provider),
        ),
        AsyncValue(hasValue: true, :final value?) => _list(context, ref, value, current: read.isCurrent),
        _ => const ReadTaskWaiting(),
      },
    );
  }

  /// Opens the form of [mapping], or of a new article.
  Future<void> _open(BuildContext context, StockMappingsRead data, SupplierItemMapping? mapping) =>
      showStockMappingForm(context, workspaceId: workspaceId, data: data, mapping: mapping, format: appFormatOf(context));

  /// The articles of [data]. While they are read again ([current] is false) they stay, none of them opens, and a line
  /// says that the page is reading.
  Widget _list(BuildContext context, WidgetRef ref, StockMappingsRead data, {required bool current}) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!current) const LinearProgressIndicator(key: ValueKey('read-refreshing')),
        // "none yet" is only what the present answer says
        if (current && data.mappings.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(l10n.stockMappingNone, key: const ValueKey('stock-mappings-none')),
          ),
        for (final m in data.mappings)
          ListTile(
            key: ValueKey('stock-mapping-${m.id}'),
            contentPadding: EdgeInsets.zero,
            title: Text(m.articleRef),
            subtitle: Text(
              data.suppliers.where((s) => s.id == m.supplierId).map((s) => s.name).firstOrNull ?? '',
            ),
            onTap: current ? () => _open(context, data, m) : null,
          ),
        TextButton.icon(
          key: const ValueKey('stock-mapping-add'),
          icon: const Icon(Icons.add),
          label: Text(l10n.stockMappingAdd),
          onPressed: current ? () => _open(context, data, null) : null,
        ),
      ],
    );
  }
}
