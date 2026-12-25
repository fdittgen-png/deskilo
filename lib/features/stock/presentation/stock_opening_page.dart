// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Enter what is on your shelves" (`/stock/opening`): every item that never moved, one line each, with its place, the
// quantity and what one unit cost before VAT. One Confirm books them as the opening stock, at most 200 lines a request.
// What was booked leaves the page; what was refused stays with the reason at its line; what got no answer is asked
// again with the same request, so nothing is booked twice.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/backend/write_may_be_saved.dart';
import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/ids/request_id.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/realtime/saved_to.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/trace/guarded.dart';
import '../../../core/ui/kit/bar_title.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/page_bar.dart';
import '../../../core/ui/loading_view.dart';
import '../../../core/ui/unsaved_changes_guard.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/stock_opening_read.dart';
import '../domain/stock_config.dart';
import '../domain/stock_opening.dart';
import '../domain/stock_operations.dart';
import '../providers/stock_providers.dart';
import 'put_away_tags.dart';
import 'stock_config_text.dart';
import 'stock_opening_foot.dart';
import 'stock_opening_line.dart';
import 'stock_read_failed.dart';

/// The width the lines stop growing at: beyond it the eye loses the row.
const double _widest = 1100;

/// One line that is sent: the fields it came from and what they said.
typedef _Sent = ({StockOpeningDraft draft, StockOpeningLine line});

/// The page that enters the opening stock.
class StockOpeningPage extends ConsumerWidget {
  const StockOpeningPage({super.key, this.itemId});

  /// The item the page opens at; null: at the first line.
  final String? itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final Widget body;
    if (workspace == null) {
      body = const LoadingView();
    } else {
      final provider = stockOpeningProvider(workspace.id);
      body = StockRead<StockOpeningData>(
        keyName: 'stock-opening',
        fills: true,
        value: ref.watch(provider),
        onRetry: () => ref.invalidate(provider),
        data: (data) => _Opening(
          key: ValueKey('stock-opening-${workspace.id}'),
          workspaceId: workspace.id,
          currency: workspace.currencyCode,
          data: data,
          itemId: itemId,
        ),
      );
    }
    return Scaffold(
      appBar: titledPageBar(
        context,
        title: BarTitle(l10n.stockOpeningTitle, whenCut: l10n.stockMoveReasonOpening),
        actions: [HelpDot(l10n.permModuleStock, anchor: MoneyHelpAnchor.moneyStock)],
      ),
      body: SafeArea(child: body),
    );
  }
}

/// The lines, their sum and Confirm.
class _Opening extends ConsumerStatefulWidget {
  const _Opening({
    super.key,
    required this.workspaceId,
    required this.currency,
    required this.data,
    required this.itemId,
  });

  final String workspaceId;
  final String currency;
  final StockOpeningData data;
  final String? itemId;

  @override
  ConsumerState<_Opening> createState() => _OpeningState();
}

class _OpeningState extends ConsumerState<_Opening> {
  final _scroll = ScrollController();

  /// Says that a field changed: the sum, the line and the leave question listen.
  final _typed = ValueNotifier<int>(0);
  List<StockOpeningDraft> _drafts = [];

  /// The lines booked from this page: a list read before the booking still names them.
  final _booked = <String>{};

  /// A request that got no answer: it is sent again as it was, with its id, before anything else.
  ({List<_Sent> lines, String requestId})? _unanswered;
  bool _sending = false;

  /// What the last Confirm did, in words.
  List<StockOpeningSaid> _said = const [];

  @override
  void initState() {
    super.initState();
    _take(widget.data);
    if (widget.itemId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _drafts.firstOrNull?.item.itemId == widget.itemId) _drafts.first.focus.requestFocus();
      });
    }
  }

  @override
  void didUpdateWidget(_Opening old) {
    super.didUpdateWidget(old);
    if (!identical(old.data, widget.data)) _take(widget.data);
  }

  @override
  void dispose() {
    for (final d in _drafts) {
      d.dispose();
    }
    _scroll.dispose();
    _typed.dispose();
    super.dispose();
  }

  /// Takes the lines of [data], the item the page was opened at first. What is typed in a line stays; a line that is
  /// gone goes, unless its request is still without an answer.
  void _take(StockOpeningData data) {
    final had = {for (final d in _drafts) d.item.key: d};
    final waiting = {for (final s in _unanswered?.lines ?? const <_Sent>[]) s.draft.item.key};
    final places = [for (final p in data.places) p.id];
    final next = [
      for (final item in data.items)
        if (!_booked.contains(item.key))
          had.remove(item.key) ??
              StockOpeningDraft(
                item,
                placeId: stockOpeningPlace(home: item.homePlaceId, places: places),
                onEdit: () => _typed.value++,
              ),
    ];
    for (final key in waiting) {
      if (had.remove(key) case final draft?) next.add(draft);
    }
    bool asked(StockOpeningDraft d) => d.item.itemId == widget.itemId;
    _drafts = [...next.where(asked), ...next.where((d) => !asked(d))];
    _letGo(had.values.toList());
  }

  /// Disposes [drafts] once the fields that showed them are gone.
  void _letGo(List<StockOpeningDraft> drafts) => WidgetsBinding.instance.addPostFrameCallback((_) {
    for (final d in drafts) {
      d.dispose();
    }
  });

  /// Whether leaving would lose something.
  bool get _dirty => _sending || _unanswered != null || _drafts.any((d) => d.isDirty);

  /// Whether [draft] may be changed: not while it is sent or may have arrived.
  bool _open(StockOpeningDraft draft) =>
      !_sending && !(_unanswered?.lines.any((s) => identical(s.draft, draft)) ?? false);

  StockOpeningRead _read(StockOpeningDraft draft) =>
      readStockOpening(draft.item, draft.typed, locale: appFormatOf(context).locale, currency: widget.currency);

  /// Puts the cursor into the quantity of the line after [at], or leaves the last one.
  void _next(int at) {
    for (final d in _drafts.skip(at + 1)) {
      if (!d.item.perPiece && _open(d)) return d.focus.requestFocus();
    }
    FocusScope.of(context).unfocus();
  }

  /// Brings [draft] into view and puts the cursor into it.
  void _show(StockOpeningDraft draft) {
    final at = _drafts.indexOf(draft);
    // lines out of view are not built, so the list first goes about where the line is
    if (draft.focus.context == null && _scroll.hasClients) {
      _scroll.jumpTo(_scroll.position.maxScrollExtent * at / _drafts.length);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) draft.focus.requestFocus();
    });
  }

  /// Reads a tag into [draft]: one tag is one piece, wherever on the page it was read.
  void _piece(StockOpeningDraft draft, String raw) {
    final read = draft.pieces.read(
      raw,
      context.l10n,
      readElsewhere: (code) => _drafts.any((d) => d.pieces.codes.contains(code)),
    );
    // a refused tag changes nothing but the words under the field
    read ? draft.touched() : _typed.value++;
  }

  /// What a problem of a line says.
  String _words(AppLocalizations l10n, StockOpeningProblem problem) => switch (problem) {
    StockOpeningProblem.quantity => stockRefusalText(l10n, StockRefusal.quantityInvalid),
    StockOpeningProblem.place => l10n.stockRequiredPlace,
    StockOpeningProblem.lotCode => l10n.stockOpeningLotMissing,
    StockOpeningProblem.expiry => stockRefusalText(l10n, StockRefusal.expiryRequired),
    StockOpeningProblem.unitCost => l10n.stockOpeningCostInvalid,
  };

  /// The lines to send; null when one of them is not right: it is named, and nothing is sent.
  List<_Sent>? _lines() {
    final l10n = context.l10n;
    final lines = <_Sent>[];
    final wrong = <StockOpeningDraft>[];
    for (final draft in _drafts.where(_open)) {
      final read = _read(draft);
      draft.say(null);
      if (read.problem case final problem?) {
        draft.say(_words(l10n, problem), at: problem);
        wrong.add(draft);
      } else if (read.line case final line?) {
        lines.add((draft: draft, line: line));
      }
    }
    if (wrong.isEmpty) return lines;
    setState(
      () => _said = [
        for (final d in wrong.take(3)) (text: l10n.stockOpeningAtLine(_nameOf(d.item), d.problem!), good: false),
      ],
    );
    _show(wrong.first);
    return null;
  }

  /// The item as a message names it.
  String _nameOf(StockOpeningItem item) => [item.name, ?item.variantLabel].join(' · ');

  /// Books what was entered, one request after the other, and stops at the first one that was not booked.
  Future<void> _confirm(String openingPlaceId) async {
    final l10n = context.l10n;
    final lines = _lines();
    if (lines == null) return;
    final waiting = _unanswered;
    if (lines.isEmpty && waiting == null) {
      setState(() => _said = [(text: l10n.stockOpeningNothing, good: false)]);
      return;
    }
    final requests = [
      ?waiting,
      for (final part in stockOpeningRequests(lines)) (lines: part, requestId: newRequestId()),
    ];
    setState(() {
      _sending = true;
      _said = const [];
    });
    final done = <_Sent>[];
    Object? failed;
    for (final request in requests) {
      failed = await _book(request, openingPlaceId);
      if (!mounted) return;
      if (failed != null) {
        _refused(request, failed);
        break;
      }
      _unanswered = null;
      done.addAll(request.lines);
      _leave(request.lines);
    }
    final total = lines.length + (waiting?.lines.length ?? 0);
    setState(() {
      _sending = false;
      _said = _outcome(l10n, done, failed, left: total - done.length);
    });
    if (done.isNotEmpty) await _reload();
  }

  /// Sends one request; null when it is booked, else what came instead.
  Future<Object?> _book(({List<_Sent> lines, String requestId}) request, String openingPlaceId) async {
    Object? failed;
    await guardSave(
      domain: 'stock',
      message: 'the opening stock was not booked',
      requestId: request.requestId,
      action: () => ref
          .read(stockOperationsProvider)
          .openStock(
            widget.workspaceId,
            [for (final s in request.lines) s.line],
            request.requestId,
            openingPlaceId: openingPlaceId,
          ),
      problem: (e) {
        failed = e;
        return '';
      },
    );
    return failed;
  }

  /// Takes the booked [lines] off the page.
  void _leave(List<_Sent> lines) {
    final gone = [for (final s in lines) s.draft];
    _booked.addAll([for (final d in gone) d.item.key]);
    setState(
      () => _drafts = [
        for (final d in _drafts)
          if (!_booked.contains(d.item.key)) d,
      ],
    );
    _letGo(gone);
  }

  /// Keeps a [request] that may have arrived for the next Confirm, and puts a refusal at the line it names.
  void _refused(({List<_Sent> lines, String requestId}) request, Object error) {
    final mayBeBooked = writeMayBeSaved(error);
    _unanswered = mayBeBooked ? request : null;
    if (mayBeBooked) return;
    final at = stockOpeningRefusedLine(error);
    if (at == null || at < 0 || at >= request.lines.length) return;
    final draft = request.lines[at].draft
      ..say(
        _problemOf(error),
        at: switch (error) {
          StockConfigRefused(reason: StockRefusal.locationForeign) => StockOpeningProblem.place,
          StockConfigRefused(reason: StockRefusal.costInvalid) => StockOpeningProblem.unitCost,
          _ => StockOpeningProblem.quantity,
        },
      );
    _show(draft);
  }

  /// A refusal of the server in words.
  String _problemOf(Object error) =>
      error is StockTagRefused ? putAwayProblem(context.l10n, error) : stockProblemText(context.l10n, error);

  /// What a Confirm did: what is booked and its worth, and what is not and why.
  List<StockOpeningSaid> _outcome(AppLocalizations l10n, List<_Sent> done, Object? failed, {required int left}) {
    final waiting = _unanswered;
    final at = failed == null ? null : _drafts.where((d) => d.problem != null).firstOrNull;
    return [
      if (done.isNotEmpty) (text: l10n.stockOpeningBooked(done.length), good: true),
      if (failed != null && waiting != null)
        (text: l10n.stockOpeningMayBeSaved(waiting.lines.length), good: false)
      else if (failed != null) ...[
        (text: at == null ? _problemOf(failed) : l10n.stockOpeningAtLine(_nameOf(at.item), at.problem!), good: false),
        (text: l10n.stockOpeningNotBooked(left), good: false),
      ],
    ];
  }

  /// Reads again what shows the stock: this page's lines, the goods, the items and the value.
  Future<void> _reload() => savedTo(ref, const ['stock_movements']);

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final opening = widget.data.openingPlaceId;
    if (opening == null) return StockOpeningInstead(text: l10n.stockOpeningNotOpen);
    if (widget.data.places.isEmpty) {
      return StockOpeningInstead(
        key: const ValueKey('stock-opening-no-place'),
        text: l10n.stockOpeningNoPlace,
        action: l10n.stockOpeningAddPlace,
        onAction: () => context.push(Routes.stockPlacesAdd),
      );
    }
    final separator = ref.watch(stockAddressSeparatorProvider);
    final places = [for (final p in widget.data.places) (p.id, stockAddress(p, separator))];
    return UnsavedChangesGuard(
      isDirty: () => _dirty,
      refreshOn: _typed,
      child: LayoutBuilder(
        builder: (context, box) {
          // content-fit: a row of the table holds four fields with their whole names
          final asTable = box.maxWidth >= MediaQuery.textScalerOf(context).scale(StockOpeningLineTile.tableFrom);
          return Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              // content-fit: the fields of one line stay close enough to be read as a row
              constraints: const BoxConstraints(maxWidth: _widest),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(AppSpacing.md),
                      itemCount: _drafts.length + 1,
                      itemBuilder: (context, i) => i == 0
                          ? Padding(
                              padding: const EdgeInsets.only(bottom: AppSpacing.md),
                              child: Align(
                                alignment: AlignmentDirectional.centerStart,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: MasterListMetrics.introMaxWidth),
                                  child: Text(
                                    _drafts.isEmpty ? l10n.stockOpeningNone : l10n.stockOpeningIntro,
                                    key: ValueKey(_drafts.isEmpty ? 'stock-opening-none' : 'stock-opening-intro'),
                                  ),
                                ),
                              ),
                            )
                          : _line(i - 1, places, asTable: asTable),
                    ),
                  ),
                  StockOpeningFoot(
                    said: _said,
                    drafts: _drafts,
                    typed: _typed,
                    currency: widget.currency,
                    onConfirm: _sending ? null : () => unawaited(_confirm(opening)),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// The line at [at], built again with every change on the page.
  Widget _line(int at, List<(String, String)> places, {required bool asTable}) {
    final draft = _drafts[at];
    return ListenableBuilder(
      key: ValueKey('stock-opening-line-${draft.item.key}'),
      listenable: _typed,
      builder: (context, _) => StockOpeningLineTile(
        draft: draft,
        no: at + 1,
        places: places,
        currency: widget.currency,
        asTable: asTable,
        enabled: _open(draft),
        onNext: () => _next(at),
        onPiece: (raw) => _piece(draft, raw),
      ),
    );
  }
}
