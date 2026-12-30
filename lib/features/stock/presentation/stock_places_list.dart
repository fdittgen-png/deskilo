// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4608 -- the Places page: the places of the business as a table at the desk and as cards on a phone,
// with the page's bar (add a place, print the labels of the places shown). The editor of one place and
// the words both share are in stock_place_editor.dart.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/files/file_delivery.dart';
import '../../../core/files/file_delivery_notice.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/capitalize.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/place_seams.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/scan/scan_scope.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/place_page_button.dart';
import '../../../l10n/app_localizations.dart';
import '../application/stock_reads.dart';
import '../domain/place_labels_pdf.dart';
import '../domain/stock_config.dart';
import '../domain/stock_config_check.dart';
import '../domain/stock_tags.dart';
import '../providers/stock_providers.dart';
import 'stock_config_text.dart';
import 'stock_place_editor.dart';
import 'stock_place_stands_field.dart';
import 'stock_read_failed.dart';
import 'stock_screen_scan.dart';
import 'stock_tags_dialog.dart';

/// A place as a person reads it in the list: its address, a system place its code and name.
String _placeAddress(StockPlaceConfig p, String separator) => p.virtual ? stockPlaceCodeTitle(p) : stockAddress(p, separator);

/// A place no longer in use is struck through, in the table as on a phone.
TextStyle? _placeStyle(StockPlaceConfig p) => p.active ? null : const TextStyle(decoration: TextDecoration.lineThrough);

/// What kind of place [p] is, in words for every kind the server knows: its own places, the road between two places, and
/// the places of the business.
@visibleForTesting
String stockPlaceKindShown(AppLocalizations l10n, StockPlaceConfig p) => p.virtual
    ? l10n.stockPlaceVirtual
    : p.inTransit
    ? l10n.stockPlaceInTransit
    : stockPlaceKindLabel(l10n, p.kind);

/// What a place is used for: whether a site receives from suppliers, and the role of a place below one.
String _placeUse(AppLocalizations l10n, StockPlaceConfig p) {
  if (p.virtual) return '';
  final site = stockKindLevel(p.kind) == 1;
  return [
    if (site && p.receivesFromSuppliers) l10n.stockPlaceReceivesYes,
    if (site && !p.receivesFromSuppliers) l10n.stockPlaceReceivesNo,
    if (p.pickRole != null) stockPlaceRoleLabel(l10n, p.pickRole!),
  ].join(' · ');
}

/// Where a place stands, itself or with the place around it; empty where nobody said it.
String _placeStands(AppLocalizations l10n, StockPlaceConfig p) => switch (p.standing) {
  final at? => stockStandingText(l10n, at),
  null => '',
};

/// One place on a phone: its address, then its kind, name, where it stands and its use on a second line.
Widget _placeCard(AppLocalizations l10n, StockPlaceConfig p, String separator, {VoidCallback? onTags, bool pages = false}) {
  final use = _placeUse(l10n, p);
  final stands = _placeStands(l10n, p);
  return ListTile(
    key: ValueKey('stock-place-${p.id}'),
    title: Text(_placeAddress(p, separator), style: _placeStyle(p)),
    subtitle: Text(
      [
        stockPlaceKindShown(l10n, p),
        if (!p.virtual && p.name.isNotEmpty) p.name,
        if (stands.isNotEmpty) stands,
        if (use.isNotEmpty) use,
      ].join(' · '),
    ),
    trailing: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (p.standing?.place case final at? when pages)
          PlacePageButton(key: ValueKey('stock-place-page-${p.id}'), place: at, name: p.standing?.names.lastOrNull, signOnly: true),
        if (onTags != null)
          IconButton(key: ValueKey('stock-place-tags-${p.id}'), icon: const Icon(Icons.nfc), tooltip: l10n.stockTagsOpen, onPressed: onTags),
      ],
    ),
  );
}

/// The Places page of [workspaceId]: the places as a table at the desk (address, name, kind, where it stands, use, barcode;
/// filtered, sorted, its columns chosen) and as two-line cards on a phone. A place opens its editor; one is
/// added from the page's bar, where the labels of the places shown are printed too.
class StockPlacesBody extends ConsumerStatefulWidget {
  const StockPlacesBody({
    super.key,
    required this.workspaceId,
    required this.onChanged,
    this.canEdit = true,
    this.addFirst = false,
  });

  final String workspaceId;
  final VoidCallback onChanged;

  /// Whether the person may add and edit places (the server asks the same).
  final bool canEdit;

  /// #4350 -- the first-run link: the editor of a new place opens once the places are read.
  final bool addFirst;

  @override
  ConsumerState<StockPlacesBody> createState() => _PlacesSheetState();
}

class _PlacesSheetState extends ConsumerState<StockPlacesBody> {
  AsyncValue<List<StockPlaceConfig>> _places = const AsyncLoading();

  /// The ids of the places the table shows, in its order: what Print labels prints.
  List<String> _shown = const [];

  @override
  void initState() {
    super.initState();
    unawaited(_open());
  }

  /// The first read; then, for the first-run link (#4350), the editor of a new place.
  Future<void> _open() async {
    await _load();
    final all = _places.value;
    if (all != null && mounted && widget.addFirst && widget.canEdit) await _edit(all, null);
  }

  /// Reads the places. What is shown stays until the answer is there, so the filter and the sort a person
  /// set are kept across a save.
  Future<void> _load() async {
    final read = await AsyncValue.guard(_read);
    if (mounted) setState(() => _places = read);
  }

  void _retry() {
    setState(() => _places = const AsyncLoading());
    unawaited(_load());
  }

  /// The labels of the places shown (the real ones, in use) as a PDF, handed to the file saver.
  Future<void> _printLabels(List<StockPlaceConfig> shown, String separator) async {
    final l10n = context.l10n;
    final labels = [
      for (final p in shown)
        if (p.isAddressable && p.active)
          PlaceLabel(
            address: stockAddress(p, separator),
            barcode: p.barcode ?? stockAddress(p, separator),
            name: p.name,
          ),
    ];
    if (labels.isEmpty) {
      AppSnack.info(context, l10n.stockPlacesLabelsNone);
      return;
    }
    // #4411 -- the shared guarded path: traced at error, and a lost
    // connection or a known refusal said in its own words.
    await runGuarded(
      context,
      domain: 'stock',
      message: 'the place labels were not made',
      errorText: l10n.commonSaveFailed,
      action: () async {
        final regular = await rootBundle.load('assets/fonts/Roboto-Regular.ttf');
        final bold = await rootBundle.load('assets/fonts/Roboto-Bold.ttf');
        final bytes = await buildPlaceLabelsPdf(
          labels: labels,
          baseFont: pw.Font.ttf(regular),
          boldFont: pw.Font.ttf(bold),
        );
        if (!mounted) return;
        final delivery = await deliverFile(context, ref, bytes: bytes, fileName: 'deskilo-place-labels.pdf');
        if (!mounted) return;
        announceFileDelivery(context, delivery, retry: () => unawaited(_printLabels(shown, separator)));
      },
    );
  }

  // read at the time, so a read that cannot be made is the page's own failure
  Future<List<StockPlaceConfig>> _read() async => StockReads(ref.read(stockConfigCommandsProvider)).places(widget.workspaceId);

  Future<void> _edit(List<StockPlaceConfig> all, StockPlaceConfig? place) async {
    final saved = await showStockPlaceEditor(
      context,
      ref.read(stockConfigCommandsProvider),
      workspaceId: widget.workspaceId,
      place: place,
      all: all,
    );
    if (saved && mounted) {
      widget.onChanged();
      await _load();
    }
  }

  /// A scanner's code (#4359): a place opens its editor.
  Future<void> _fromScanner(String code) async {
    final answer = await StockScreenScan(ref).resolve(context, widget.workspaceId, code);
    final scanned = answer?.place;
    final all = _places.value;
    if (scanned == null || all == null || !mounted || !widget.canEdit) return;
    final place = all.where((p) => p.id == scanned.id).firstOrNull;
    if (place != null) await _edit(all, place);
  }

  /// The places the table shows, in its order.
  List<StockPlaceConfig> _shownOf(List<StockPlaceConfig> all) {
    final byId = {for (final p in all) p.id: p};
    return [
      for (final id in _shown) ?byId[id],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final all = _places.value;
    final separator = ref.watch(stockAddressSeparatorProvider);
    return Scaffold(
      appBar: pageBar(
        context,
        title: l10n.stockPlacesTitle,
        actions: [
          HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStockPlaces),
          _printButton(context, all, separator),
          if (widget.canEdit)
            pageBarAction(
              key: const ValueKey('stock-place-add'),
              label: l10n.stockPlacesAdd,
              onPressed: all == null ? null : () => _edit(all, null),
            ),
        ],
      ),
      body: ScanScope(
        enabled: StockScreenScan(ref).on,
        onScan: (code) => unawaited(_fromScanner(code)),
        child: _content(context, separator),
      ),
    );
  }

  /// Worded where the bar holds two worded buttons; on a phone the printer alone, named for a reader.
  Widget _printButton(BuildContext context, List<StockPlaceConfig>? all, String separator) {
    final l10n = context.l10n;
    final onPressed = all == null ? null : () => _printLabels(_shownOf(all), separator);
    const key = ValueKey('stock-places-print');
    const icon = Icon(Icons.print_outlined);
    if (WindowClass.of(context) == WindowClass.compact) {
      return IconButton(key: key, icon: icon, tooltip: l10n.stockPlacesPrintLabels, onPressed: onPressed);
    }
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
      child: OutlinedButton.icon(key: key, icon: icon, label: Text(l10n.stockPlacesPrintLabels), onPressed: onPressed),
    );
  }

  Widget _content(BuildContext context, String separator) {
    final l10n = context.l10n;
    final all = _places.value;
    if (all == null) {
      final error = _places.error;
      if (error == null) return const LoadingView();
      return Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: StockReadFailed(keyName: 'stock-places', error: error, onRetry: _retry),
      );
    }
    final tags = widget.canEdit && ref.watch(stockTagsProvider);
    // where it stands has a page of its own while places are booked
    final pages = ref.watch(placePagesProvider);
    void openTags(StockPlaceConfig p) => unawaited(
      showStockTagsDialog(context, workspaceId: widget.workspaceId, owner: TagOwner.place(p.id), name: stockPlaceCodeTitle(p)),
    );
    return RecordsTable<StockPlaceConfig>(
      tableId: 'stock-places',
      rows: all,
      keyOf: (p) => p.id,
      // found by its address (as the person reads it), name and barcode
      nameOf: (p) => p.name.isEmpty ? _placeAddress(p, separator) : p.name,
      searchText: (p) => '${stockAddress(p, separator)} ${p.name} ${p.barcode ?? ''} ${p.standing?.path ?? ''}',
      initialQuery: const RecordsQuery(sortColumn: 'address'),
      onShown: (keys) => _shown = keys,
      // the system's own places are shown, not edited; nor is any by a person who may only look
      onOpen: (p) {
        if (!p.virtual && widget.canEdit) unawaited(_edit(all, p));
      },
      empty: EmptyState(icon: Icons.warehouse_outlined, title: l10n.stockPlacesEmpty),
      rowActions: (p) => [
        if (tags && !p.virtual)
          RecordAction(id: 'tags', label: l10n.stockTagsOpen, icon: Icons.nfc, onRun: openTags),
        if (p.standing?.place case final at? when pages)
          RecordAction(
            id: 'place',
            label: l10n.placePageOpen,
            icon: Icons.place_outlined,
            onRun: (_) => unawaited(context.push(Routes.place(at.kind, at.id))),
          ),
      ],
      columns: [
        RecordColumn(
          id: 'address',
          label: l10n.addressTitle,
          flex: 3,
          hideable: false,
          sortKey: (p) => p.addressPath,
          sortsAsWritten: true,
          cell: (_, p) => Text(_placeAddress(p, separator), key: ValueKey('stock-place-${p.id}'), style: _placeStyle(p)),
        ),
        RecordColumn(
          id: 'name',
          label: l10n.stockPlaceName,
          flex: 3,
          sortKey: (p) => p.name,
          cell: (_, p) => Text(p.virtual ? '' : p.name),
        ),
        RecordColumn(
          id: 'kind',
          label: l10n.stockPlacesColKind,
          flex: 2,
          sortKey: (p) => stockPlaceKindShown(l10n, p),
          cell: (_, p) => Text(stockPlaceKindShown(l10n, p)),
        ),
        RecordColumn(
          id: 'stands',
          label: l10n.stockPlaceStands,
          flex: 3,
          staysBeside: false,
          shownFrom: WindowClass.medium,
          sortKey: (p) => _placeStands(l10n, p),
          cell: (_, p) => Text(_placeStands(l10n, p)),
        ),
        RecordColumn(
          id: 'use',
          label: l10n.stockPlaceRole,
          flex: 3,
          staysBeside: false,
          shownFrom: WindowClass.expanded,
          // a column stands alone: its first word starts as a sentence does
          cell: (_, p) => Text(capitalizeFirst(_placeUse(l10n, p), locale: l10n.localeName)),
        ),
        RecordColumn(
          id: 'barcode',
          label: l10n.stockPlaceBarcode,
          flex: 2,
          staysBeside: false,
          shownFrom: WindowClass.large,
          cell: (_, p) => Text(p.barcode ?? ''),
        ),
      ],
      cardBuilder: (context, p) => _placeCard(l10n, p, separator, pages: pages, onTags: tags && !p.virtual ? () => openTags(p) : null),
    );
  }
}
