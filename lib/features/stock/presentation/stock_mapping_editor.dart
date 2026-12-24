// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The articles of an item at its suppliers: the list, the way into the form of each, and stopping one that is not bought
// any more. A stopped article stays, under a heading of its own, and can be used again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/read_task.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/inline_banner.dart';
import '../../../core/ui/kit/kit_metrics.dart';
import '../application/stock_reads.dart';
import '../domain/stock_drafts.dart';
import '../domain/stock_variants.dart';
import '../providers/stock_item_providers.dart' show stockItemMappingsProvider;
import '../providers/stock_providers.dart' show stockConfigCommandsProvider;
import 'stock_mapping_form.dart';
import 'stock_mapping_text.dart';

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

/// What the page says after an article was stopped or used again: the sentence, whether it [failed], and the article
/// that Undo uses again.
typedef _UseNotice = ({String text, bool failed, String? undo});

/// The articles of one item as the item's page reads them too, so a saved one is in both when its editor closes.
class _MappingsSheet extends ConsumerStatefulWidget {
  const _MappingsSheet({required this.workspaceId, required this.itemId, required this.itemName});

  final String workspaceId;
  final String itemId;
  final String itemName;

  @override
  ConsumerState<_MappingsSheet> createState() => _MappingsSheetState();
}

class _MappingsSheetState extends ConsumerState<_MappingsSheet> {
  /// Whether an article is being stopped or used again; nothing else can be pressed meanwhile.
  bool _busy = false;
  _UseNotice? _notice;

  /// Stops using [mapping], or uses it again when [active]. Only that is sent, for the article as it was read, so what
  /// somebody else changed in the meantime is never overwritten. However it ends, the list is read again and shows what
  /// the server holds.
  Future<void> _setUse(SupplierItemMapping mapping, {required bool active}) async {
    if (_busy) return;
    final l10n = context.l10n;
    final commands = ref.read(stockConfigCommandsProvider);
    final saves = SavedTables(ref, const ['supplier_item_mappings']);
    final requestId = newRequestId();
    setState(() {
      _busy = true;
      _notice = null;
    });
    final problem = await guardSave(
      saves: saves,
      domain: 'stock',
      message: active ? 'a supplier article was not put back in use' : 'a supplier article was not stopped',
      requestId: requestId,
      action: () => commands.saveMapping(
        widget.workspaceId,
        mapping: SupplierMappingDraft.use(active: active),
        requestId: requestId,
        mappingId: mapping.id,
        expectedRevision: mapping.revision,
      ),
      problem: (e) => stockMappingProblemText(l10n, e, notDone: l10n.stockMappingUseUnchanged),
    );
    if (problem != null) await saves.readAgain();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _notice = problem != null
          ? (text: problem, failed: true, undo: null)
          : active
          ? (text: l10n.stockMappingUsedAgain(mapping.articleRef), failed: false, undo: null)
          : (text: l10n.stockMappingStopped(mapping.articleRef), failed: false, undo: mapping.id);
    });
  }

  /// Opens the form of [mapping], or of a new article.
  Future<void> _open(StockMappingsRead data, SupplierItemMapping? mapping) {
    setState(() => _notice = null);
    return showStockMappingForm(
      context,
      workspaceId: widget.workspaceId,
      itemName: widget.itemName,
      data: data,
      mapping: mapping,
      format: appFormatOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = stockItemMappingsProvider((workspaceId: widget.workspaceId, itemId: widget.itemId));
    ref.listen(provider, (_, next) {
      if (next.error case final error? when !next.isLoading) {
        TraceLogger.instance.warn('stock', 'the supplier articles could not be read', error: error, stackTrace: next.stackTrace);
      }
    });
    final read = ref.watch(provider).settledRead;
    final stopped = read.isCurrent && !_busy ? read.value?.mappings.where((m) => !m.active && m.id == _notice?.undo).firstOrNull : null;
    return ReadTaskFrame(
      title: l10n.stockMappingsTitle(widget.itemName),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_notice case final notice?)
            Semantics(
              liveRegion: true,
              child: InlineBanner(
                key: const ValueKey('stock-mapping-notice'),
                icon: notice.failed ? Icons.error_outline : Icons.check,
                severity: notice.failed ? InlineBannerSeverity.error : InlineBannerSeverity.info,
                text: notice.text,
                actionKey: const ValueKey('stock-mapping-undo'),
                actionLabel: stopped == null ? null : l10n.kitCommitUndo,
                onAction: stopped == null ? null : () => _setUse(stopped, active: true),
              ),
            ),
          switch (read) {
            AsyncError(:final error) => ReadFailureBanner(
              key: const ValueKey('stock-mappings-failed'),
              error: error,
              onRetry: () => ref.invalidate(provider),
            ),
            AsyncValue(hasValue: true, :final value?) => _list(value, current: read.isCurrent && !_busy),
            _ => const ReadTaskWaiting(),
          },
        ],
      ),
    );
  }

  /// The articles of [data], those in use before the stopped ones. While they are read again or one is saved ([current]
  /// is false) they stay, none of them opens, and a line says that the page is working.
  Widget _list(StockMappingsRead data, {required bool current}) {
    final l10n = context.l10n;
    final used = [for (final m in data.mappings) if (m.active) m];
    final stopped = [for (final m in data.mappings) if (!m.active) m];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!current) const LinearProgressIndicator(key: ValueKey('read-refreshing')),
        // "none" is only what the present answer says
        if (current && used.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Text(
              stopped.isEmpty ? l10n.stockMappingNone : l10n.stockMappingNoneInUse,
              key: const ValueKey('stock-mappings-none'),
            ),
          ),
        for (final m in used) ..._article(data, m, current: current),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: const ValueKey('stock-mapping-add'),
            style: _asHighAsAFinger,
            icon: const Icon(Icons.add),
            label: Text(l10n.stockMappingAdd),
            onPressed: current ? () => _open(data, null) : null,
          ),
        ),
        if (stopped.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.md),
          Semantics(
            header: true,
            child: Text(l10n.stockMappingNoLongerUsed, style: Theme.of(context).textTheme.titleSmall),
          ),
          for (final m in stopped) ..._article(data, m, current: current),
        ],
      ],
    );
  }

  /// One article: its line, which opens the form, and under it the button that stops it or uses it again.
  List<Widget> _article(StockMappingsRead data, SupplierItemMapping m, {required bool current}) => [
    ListTile(
      key: ValueKey('stock-mapping-${m.id}'),
      contentPadding: EdgeInsets.zero,
      title: Text(stockMappingLine(context.l10n, appFormatOf(context), data, m)),
      onTap: current ? () => _open(data, m) : null,
    ),
    Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton(
        key: ValueKey(m.active ? 'stock-mapping-stop-${m.id}' : 'stock-mapping-again-${m.id}'),
        style: _asHighAsAFinger,
        onPressed: current ? () => _setUse(m, active: !m.active) : null,
        child: Text(m.active ? context.l10n.stockMappingStop : context.l10n.stockMappingUseAgain),
      ),
    ),
  ];
}

/// The buttons of the list are as high as a finger needs.
final _asHighAsAFinger = TextButton.styleFrom(minimumSize: const Size(KitMetrics.minTarget, KitMetrics.minTarget));
