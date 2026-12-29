// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet for one line of an order from another server that cannot be told exactly: the supplier searches the item that is
// meant and names its variant if it has some, or sells the line as the buyer wrote it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failure/app_failure.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/privacy/recording_providers.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/text/collation.dart' show foldForSearch;
import '../../../../core/trace/refusal_text.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../core/ui/form_choice_controls.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/remote_order_commands.dart';
import '../../domain/line_variant.dart';
import '../../domain/service_item.dart';
import '../../providers/item_variants_provider.dart';
import '../../providers/money_providers.dart';
import 'remote_order_words.dart';

/// How many items the search shows at once; a longer list is searched, not scrolled.
const _shownItems = 8;

/// Asks what the line [lineId] of the sales order [salesOrderId] means, and tells the server.
Future<void> showRemoteLineSheet(
  BuildContext context, {
  required String workspaceId,
  required String salesOrderId,
  required String lineId,
}) => showTask<bool>(
  context,
  size: TaskSize.standard,
  builder: (_) => _RemoteLineSheet(workspaceId: workspaceId, salesOrderId: salesOrderId, lineId: lineId),
);

/// The sheet while it is open.
class _RemoteLineSheet extends ConsumerStatefulWidget {
  const _RemoteLineSheet({required this.workspaceId, required this.salesOrderId, required this.lineId});

  final String workspaceId;
  final String salesOrderId;
  final String lineId;

  @override
  ConsumerState<_RemoteLineSheet> createState() => _LineSheetState();
}

/// Holds what was searched and chosen.
class _LineSheetState extends ConsumerState<_RemoteLineSheet> {
  final _search = TextEditingController();
  late final SavedTables _saves = SavedTables(ref, remoteSaleTables);
  bool _asWritten = false;
  ServiceItem? _item;
  String? _variant;

  /// Whether the chosen item has variants, so that one has to be named.
  bool _hasVariants = false;

  /// What is still missing, under its field.
  Map<String, String> _missing() {
    final l10n = context.l10n;
    return {
      if (!_asWritten && _item == null) 'choice': l10n.otherOrderChooseMissing,
      if (_hasVariants && _variant == null) 'variant': l10n.otherOrderChooseVariantMissing,
    };
  }

  /// Tells the server; what it refuses is said in the sheet.
  Future<String?> _save() async {
    // the words of the line are invented while the app is filmed: nothing is chosen for them
    if (ref.read(recordingPrivacyProvider)) return context.l10n.recordingPrivacyWriteRefused;
    final outcome = await ref
        .read(remoteOrderCommandProvider)
        .choose(widget.salesOrderId, widget.lineId, itemId: _item?.id, variantId: _variant);
    if (!mounted) return null;
    final problem = remoteOrderProblem(context.l10n, outcome);
    if (outcome is CommandDone<void>) await _saves.readAgain();
    return problem;
  }

  /// Takes a choice into the sheet and shows it.
  void _choose(VoidCallback refresh, {ServiceItem? item}) {
    setState(() {
      _asWritten = item == null;
      _item = item;
      _variant = null;
    });
    refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // read with the order and never held here, so that its words change with the filming of the app
    final line = ref
        .watch(remoteOrderProvider((workspaceId: widget.workspaceId, documentId: widget.salesOrderId)))
        .settled
        ?.lines
        .where((l) => l.id == widget.lineId)
        .firstOrNull;
    final items = ref.watch(allServicesProvider);
    final item = _item;
    final variants = item == null
        ? null
        : ref.watch(itemVariantsProvider((workspaceId: widget.workspaceId, itemId: item.id)));
    // empty-ok: a read that failed is shown under the item, and the server asks for the variant itself
    final choices = variants?.settled ?? const <LineVariant>[]; // empty-ok: a failed read has its banner with Try again
    _hasVariants = choices.isNotEmpty;
    return AppFormSheet(
      title: l10n.otherOrderChooseTitle,
      submitLabel: l10n.otherOrderChoose,
      submitKey: const ValueKey('remote-line-save'),
      submitWaits: variants?.isLoading ?? false,
      onDispose: _search.dispose,
      validate: _missing,
      onSubmit: _save,
      builder: (context, refresh) => [
        if (line != null) ...[
          Text(line.description, style: Theme.of(context).textTheme.titleMedium),
          for (final doubt in line.doubts) Text(remoteLineDoubtText(l10n, doubt)),
        ],
        const FormGap.small(),
        _option('remote-line-as-written', l10n.otherOrderAsWritten, chosen: _asWritten, choose: () => _choose(refresh)),
        const FormGap.small(),
        AppTextField(
          key: const ValueKey('remote-line-search'),
          controller: _search,
          label: l10n.otherOrderChooseItem,
          onChanged: (_) => refresh(),
        ),
        const FieldProblem(fieldKey: 'choice'),
        ..._items(items, refresh),
        if (variants?.error case final error?)
          ReadFailureBanner(
            error: error,
            retryKey: const ValueKey('remote-line-variants-retry'),
            onRetry: () => ref.invalidate(itemVariantsProvider((workspaceId: widget.workspaceId, itemId: item!.id))),
            refusal: knownRefusalText(l10n, error),
          ),
        if (choices.isNotEmpty) ...[
          const FormGap(),
          AppDropdownField<String>(
            key: const ValueKey('remote-line-variant'),
            label: l10n.stockMappingVariant,
            value: _variant,
            items: [for (final v in choices) (v.id, v.label)],
            onChanged: (id) {
              setState(() => _variant = id);
              refresh();
            },
          ),
          const FieldProblem(fieldKey: 'variant'),
        ],
      ],
    );
  }

  /// The items that fit what was searched, the chosen one always among them.
  List<Widget> _items(AsyncValue<List<ServiceItem>> read, VoidCallback refresh) {
    if (read.error case final error?) {
      return [
        ReadFailureBanner(
          error: error,
          retryKey: const ValueKey('remote-line-items-retry'),
          onRetry: () => ref.invalidate(allServicesProvider),
          refusal: knownRefusalText(context.l10n, error),
        ),
      ];
    }
    final words = foldForSearch(_search.text.trim());
    final found = [
      for (final s in read.value ?? const <ServiceItem>[]) // empty-ok: while it reads there is nothing to choose yet
        if (s.id != _item?.id && foldForSearch(s.name).contains(words)) s,
    ].take(_shownItems);
    return [
      for (final s in [?_item, ...found])
        _option('remote-line-item-${s.id}', s.name, chosen: s.id == _item?.id, choose: () => _choose(refresh, item: s)),
    ];
  }

  /// One thing to choose, marked when it is chosen.
  Widget _option(String key, String label, {required bool chosen, required VoidCallback choose}) => ListTile(
    key: ValueKey(key),
    contentPadding: EdgeInsets.zero,
    selected: chosen,
    leading: Icon(chosen ? Icons.radio_button_checked : Icons.radio_button_unchecked),
    title: Text(label),
    onTap: choose,
  );
}
