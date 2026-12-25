// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3610 — the search window (Ctrl/⌘+K, or the bar's search button): one
// field, and what it finds — pages, actions and records — each saying what
// it is and where. Before anything is typed it lists the reader's recent
// items. What is offered is asked again on every build (a permission taken
// away while the window is open takes the page, the action or the record
// source with it) and once more when a result is opened. Typing is
// debounced; an older answer never replaces a newer one.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/text/search_match.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/app_dialog.dart';
import '../../../core/ui/form_kit.dart';
import '../../../core/ui/open_modal.dart';
import '../application/search_run.dart';
import '../domain/search_result.dart';
import '../providers/search_providers.dart';

/// A page or an action search offers, and how it is opened.
class SearchOffer {
  const SearchOffer(this.result, this.open, {this.words});

  final SearchResult result;
  final VoidCallback open;

  /// The everyday words it is found by beside its title: searched, never shown.
  final String? words;
}

/// What the reader may find now: the pages and actions, and the record
/// sources.
typedef SearchOffers = ({List<SearchOffer> fixed, List<SearchSource> sources});

/// How long typing rests before the records are asked.
const Duration searchDebounce = Duration(milliseconds: 250);

/// Opens the search window over [context].
Future<void> showSearchPalette(
  BuildContext context, {
  required SearchOffers Function(BuildContext context, WidgetRef ref) offers,
  required ValueChanged<String> openRoute,
}) => showAppDialog<void>(
  context: context,
  builder: (_) => _SearchPalette(offers: offers, openRoute: openRoute),
);

class _SearchPalette extends ConsumerStatefulWidget {
  const _SearchPalette({
    required this.offers,
    required this.openRoute,
  });

  final SearchOffers Function(BuildContext context, WidgetRef ref) offers;

  /// Opens a record's address.
  final ValueChanged<String> openRoute;

  @override
  ConsumerState<_SearchPalette> createState() => _SearchPaletteState();
}

class _SearchPaletteState extends ConsumerState<_SearchPalette> {
  final _text = TextEditingController();
  final _run = SearchRun();
  Timer? _wait;
  List<SearchResult> _records = const [];
  SearchOffers _offers = (fixed: const [], sources: const []);
  int _selected = 0;
  List<SearchResult> _shown = const [];

  @override
  void dispose() {
    _wait?.cancel();
    _run.discard();
    _text.dispose();
    super.dispose();
  }

  void _typed(String _) {
    _wait?.cancel();
    setState(() {
      _selected = 0;
      _records = const [];
    });
    final query = _text.text.trim();
    if (query.isEmpty) {
      _run.discard();
      return;
    }
    _wait = Timer(searchDebounce, () => unawaited(_ask(query)));
  }

  Future<void> _ask(String query) async {
    final scope = ref.read(searchScopeProvider);
    if (scope == null) return;
    final found = await _run.run(
      scope,
      query,
      _offers.sources,
      currentScope: () => mounted ? ref.read(searchScopeProvider) : null,
    );
    if (found == null || !mounted || _text.text.trim() != query) return;
    setState(() => _records = found);
  }

  void _open(SearchResult result) {
    // Asked again now: what may be opened is what is offered this frame.
    final fixed = {for (final o in _offers.fixed) o.result.id: o};
    final source = _offers.sources
        .where((s) => s.id == result.source)
        .firstOrNull;
    final offer = fixed[result.id];
    final route = result.route;
    final task = source is SearchTaskSource ? source : null;
    if (offer == null && task == null && (route == null || source == null)) {
      return;
    }
    ref.read(searchRecentsProvider.notifier).opened(result);
    Navigator.of(context).pop();
    if (offer != null) {
      offer.open();
    } else if (task != null) {
      task.open(result);
    } else {
      widget.openRoute(route!);
    }
  }

  /// [r] as its [source] offers it now: a setting or a function says its
  /// state of now, not the one it had when it was found.
  SearchResult? _asNow(SearchResult r, SearchSource? source) =>
      source is SearchTaskSource ? source.now(r) : r;

  /// What the window lists for the text typed: the finds, or the recent items while nothing is typed.
  List<SearchResult> _results() {
    final fixed = [for (final o in _offers.fixed) o.result];
    final sources = {for (final s in _offers.sources) s.id: s};
    bool offered(SearchResult r) => r.kind.found
        ? sources.containsKey(r.source)
        : fixed.contains(r);
    final query = _text.text.trim();
    if (query.isEmpty) {
      // Recent items, as they are offered now: a page or an action by its
      // current words, a record only while its source may be asked.
      return [
        for (final r in ref.watch(searchRecentsProvider))
          if (offered(r) && r.kind.found)
            ?_asNow(r, sources[r.source])
          else if (offered(r))
            fixed[fixed.indexOf(r)],
      ];
    }
    final recent = ref.watch(searchRecentsProvider);
    int rank(SearchResult r) {
      final i = recent.indexOf(r);
      return i < 0 ? recent.length : i;
    }

    // #4834 — the guide after the pages and the records; otherwise the
    // order found, the recent first.
    final found = [
      for (final o in _offers.fixed)
        if (searchMatches(query, [o.result.title, o.result.where, o.words])) o.result,
      ..._records.where(offered),
    ];
    int order(SearchResult r) => r.kind == SearchKind.guide ? 1 : 0;
    final at = {for (final (i, r) in found.indexed) r: i};
    return found..sort(
      (a, b) => switch (order(a).compareTo(order(b))) {
        0 => switch (rank(a).compareTo(rank(b))) {
          0 => at[a]!.compareTo(at[b]!),
          final c => c,
        },
        final c => c,
      },
    );
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent || _shown.isEmpty) return KeyEventResult.ignored;
    final by = switch (event.logicalKey) {
      LogicalKeyboardKey.arrowDown => 1,
      LogicalKeyboardKey.arrowUp => -1,
      _ => 0,
    };
    if (by == 0) return KeyEventResult.ignored;
    setState(() => _selected = (_selected + by).clamp(0, _shown.length - 1));
    return KeyEventResult.handled;
  }

  IconData _icon(SearchKind kind) => switch (kind) {
    SearchKind.page => Icons.article_outlined,
    SearchKind.action => Icons.bolt_outlined,
    SearchKind.guide => Icons.menu_book_outlined,
    SearchKind.record => Icons.description_outlined,
    SearchKind.setting => Icons.tune_outlined,
    SearchKind.function => Icons.toggle_on_outlined,
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    ref.listen(searchScopeProvider, (_, _) {
      // Another account, server or workspace: nothing found before stays.
      _run.discard();
      setState(() => _records = const []);
    });
    _offers = widget.offers(context, ref);
    final shown = _shown = _results();
    if (_selected >= shown.length) _selected = 0;
    final query = _text.text.trim();
    return AppDialog(
      key: const ValueKey('search-palette'),
      alignment: Alignment.topCenter,
      // Tab goes field first, then the results in their order, however far
      // the list has scrolled.
      child: FocusTraversalGroup(
        policy: WidgetOrderTraversalPolicy(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: AppSpacing.gutterAll,
              child: Focus(
                canRequestFocus: false,
                skipTraversal: true,
                onKeyEvent: _onKey,
                child: AppTextField(
                  key: const ValueKey('search-field'),
                  controller: _text,
                  autofocus: true,
                  textInputAction: TextInputAction.go,
                  prefixIcon: const Icon(Icons.search),
                  hint: l10n.searchHint,
                  label: l10n.invoicingSearch,
                  onChanged: _typed,
                  onSubmitted: (_) {
                    if (shown.isNotEmpty) _open(shown[_selected]);
                  },
                ),
              ),
            ),
            if (query.isEmpty && shown.isNotEmpty)
              Padding(
                padding: AppSpacing.gutterH,
                child: Text(
                  l10n.searchRecent,
                  key: const ValueKey('search-recent'),
                  style: Theme.of(context).textTheme.labelLarge,
                ),
              ),
            if (query.isNotEmpty && shown.isEmpty)
              Padding(
                padding: AppSpacing.gutterAll,
                child: Text(
                  l10n.searchNothing(query),
                  key: const ValueKey('search-nothing'),
                ),
              ),
            Flexible(
              // Every result built (a short list): Tab reaches each one
              // however far the list has scrolled.
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final (i, r) in shown.indexed)
                      ListTile(
                        key: ValueKey('search-result-${r.id}'),
                        selected: i == _selected,
                        leading: Icon(_icon(r.kind)),
                        title: Text(r.title),
                        subtitle: Text(r.where),
                        onTap: () => _open(r),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
        ),
      ),
    );
  }
}
