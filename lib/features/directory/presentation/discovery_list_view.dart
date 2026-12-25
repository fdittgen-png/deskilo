// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../core/ui/motion.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../domain/discovery_paging.dart';
import '../domain/public_workspace.dart';
import '../providers/discovery_listing_providers.dart';
import '../providers/discovery_search_providers.dart';
import 'directory_row.dart';
import 'discovery_narrowing.dart';

/// The host a source is named by on screen.
String _sourceLabel(String origin) {
  final host = Uri.tryParse(origin)?.host ?? '';
  return host.isEmpty ? origin : host;
}

/// The loaded places, source by source: each source shows its own pages
/// and asks for its own next one, so a source that fails keeps what it
/// showed and offers to try that page again, while the others carry on.
/// Beside the map ([revealSelected]), a place selected there is scrolled
/// into view here, so both panes show the same selection.
class DiscoveryListView extends ConsumerStatefulWidget {
  const DiscoveryListView({
    super.key,
    required this.filter,
    required this.results,
    required this.selected,
    required this.onView,
    required this.onLocate,
    required this.onClear,
    required this.onAllKinds,
    required this.onClearFacets,
    this.revealSelected = false,
  });

  /// #3554 — the words and the kind this listing asked for.
  final DiscoveryFilter filter;
  final DiscoveryResults results;
  final PublicWorkspace? selected;
  final ValueChanged<PublicWorkspace> onView, onLocate;

  /// Empties the search: the way out of a query with no result.
  final VoidCallback onClear;

  /// Drops the chosen kind: the way out of a kind with no result.
  final VoidCallback onAllKinds;

  /// #2832 — drops the facts asked for: the way out of a result with none.
  final VoidCallback onClearFacets;
  final bool revealSelected;

  @override
  ConsumerState<DiscoveryListView> createState() => _DiscoveryListState();
}

class _DiscoveryListState extends ConsumerState<DiscoveryListView> {
  /// #2832 — the list opens where it was left: the offset is kept with the
  /// search, and a new filter starts at the top.
  late final ScrollController _scroll = ScrollController(
    initialScrollOffset: ref.read(discoverySearchProvider.notifier).scrolledTo(),
  )..addListener(
      () => ref.read(discoverySearchProvider.notifier).scrolled(_scroll.offset),
    );

  /// The counts and the names of silent directories, shown on request.
  var _details = false;
  final _selectedRow = GlobalKey(debugLabel: 'discovery-selected-row');

  /// Jumps toward a card not built yet before giving up on revealing it.
  static const _approaches = 2;

  /// Where the selected card sits among the cards shown, as of the last
  /// build: how a card the list has not built yet is approached.
  var _selectedAt = -1, _shownRows = 0;

  String get query => widget.filter.query;
  DiscoveryResults get results => widget.results;

  static bool _same(PublicWorkspace? a, PublicWorkspace? b) =>
      a?.id == b?.id && a?.source == b?.source;

  @override
  void didUpdateWidget(DiscoveryListView old) {
    super.didUpdateWidget(old);
    if (widget.revealSelected &&
        widget.selected != null &&
        !_same(widget.selected, old.selected)) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(_approaches));
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls the selected card into view. A card not built yet is first
  /// approached by its position among the shown cards, then revealed.
  void _reveal(int tries) {
    if (!mounted) return;
    final row = _selectedRow.currentContext;
    if (row != null) {
      if (_inView(row)) return;
      // A card reached by a jump is placed at once: the list's estimate
      // of the cards above it is still settling.
      unawaited(Scrollable.ensureVisible(
        row,
        alignment: 0.1,
        duration: tries == _approaches
            ? AppMotion.viewSwitchOf(context)
            : Duration.zero,
      ));
      return;
    }
    if (tries == 0 || _selectedAt < 0 || !_scroll.hasClients) return;
    final position = _scroll.position;
    _scroll.jumpTo(position.maxScrollExtent * _selectedAt / _shownRows);
    WidgetsBinding.instance.addPostFrameCallback((_) => _reveal(tries - 1));
  }

  /// Whether [row] is wholly inside the list's viewport: a card chosen
  /// where it already shows is not moved under the person's eyes.
  static bool _inView(BuildContext row) {
    final card = row.findRenderObject();
    final list = Scrollable.of(row).context.findRenderObject();
    if (card is! RenderBox || list is! RenderBox) return false;
    final viewport = list.localToGlobal(Offset.zero) & list.size;
    final rect = card.localToGlobal(Offset.zero) & card.size;
    return rect.top >= viewport.top && rect.bottom <= viewport.bottom;
  }

  Widget _row(PublicWorkspace w) {
    final selected = _same(widget.selected, w);
    final row = DirectoryRow(
      workspace: w,
      selected: selected,
      onView: () => widget.onView(w),
      onLocate: () => widget.onLocate(w),
    );
    return selected ? KeyedSubtree(key: _selectedRow, child: row) : row;
  }

  DiscoveryListing get _listing => ref.read(discoveryListingProvider(widget.filter).notifier);

  /// The way to more, quietly under what is there.
  Widget _more(String key, String label, VoidCallback onPressed) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
      // recorder-key-exempt: every way to more is keyed by its caller
      child: TextButton(key: ValueKey(key), onPressed: onPressed, child: Text(label)),
    ),
  );

  /// What follows a source's places: its progress, its failure with a
  /// retry of the same page, or the way to its next page.
  Widget? _footer(SourceListing source) {
    final l10n = context.l10n, name = _sourceLabel(source.origin), origin = source.origin;
    void more() => _listing.more(origin);
    return switch (source.status) {
      SourceStatus.loading => const LinearProgressIndicator(minHeight: MeSpace.hair),
      SourceStatus.failed => MeNotice(
        text: l10n.discoverySourceFailed(name),
        action: l10n.commonRetry,
        actionKey: ValueKey('directory-source-retry-$origin'),
        onAction: more,
      ),
      SourceStatus.ready when source.more => _more(
        'directory-source-more-$origin',
        l10n.discoveryShowMoreFrom(name),
        more,
      ),
      SourceStatus.ready => null,
    };
  }

  Widget? _moreSources() {
    final l10n = context.l10n;
    void more() => _listing.moreSources();
    if (results.sourcesLoading) return const LinearProgressIndicator(minHeight: MeSpace.hair);
    if (results.sourcesFailed) {
      return MeNotice(
        text: l10n.discoveryMoreDirectoriesFailed,
        action: l10n.commonRetry,
        actionKey: const ValueKey('directory-sources-retry'),
        onAction: more,
      );
    }
    return results.moreSources ? _more('directory-portal-more-directories', l10n.portalMoreDirectories, more) : null;
  }

  /// What an empty list says: no saved place, what to type before a search,
  /// or what was looked for and the way to start over.
  Widget _nothing({required bool savedOnly}) {
    final l10n = context.l10n, typed = query.trim();
    Widget way(String key, String label, VoidCallback onPressed) =>
        // recorder-key-exempt: every way out is keyed by its caller
        FilledButton.tonal(key: ValueKey(key), onPressed: onPressed, child: Text(label));
    Widget clear() => way('directory-clear-search', l10n.discoveryClearSearch, widget.onClear);
    if (savedOnly) {
      return MeNothing(
        key: const ValueKey('directory-empty-saved'),
        icon: Icons.bookmark_border_rounded,
        text: l10n.discoveryNoSaved,
      );
    }
    // #2832 -- facts asked for and no business that answered publishes all of them: said as that (a directory that was not
    // asked is the notice's), with the way back to every business
    if (widget.filter.hasFacets) {
      return MeNothing(
        key: const ValueKey('directory-facet-no-match'),
        icon: Icons.search_off_rounded,
        text: l10n.discoveryFacetNoMatch,
        button: way('directory-facet-clear', l10n.discoveryFiltersClear, widget.onClearFacets),
      );
    }
    // #3554 -- a kind chosen and nothing of it found: said with the kind's name, with the way back to every kind (and out
    // of the words typed)
    if (widget.filter.kind case final kind?) {
      return MeNothing(
        key: const ValueKey('directory-kind-no-match'),
        icon: Icons.search_off_rounded,
        text: l10n.discoveryKindNoMatch(businessKindChipLabel(l10n, kind) ?? kind),
        button: Wrap(
          alignment: WrapAlignment.center,
          spacing: MeSpace.s2,
          runSpacing: MeSpace.s2,
          children: [
            way('directory-kind-show-all', l10n.discoveryKindAll, widget.onAllKinds),
            if (typed.isNotEmpty) clear(),
          ],
        ),
      );
    }
    return typed.isEmpty
        ? MeNothing(
            key: const ValueKey('directory-start'),
            icon: Icons.travel_explore_outlined,
            text: l10n.discoveryStartTitle,
            hint: l10n.discoveryStartBody,
          )
        : MeNothing(
            key: const ValueKey('directory-no-match'),
            icon: Icons.search_off_rounded,
            text: l10n.discoveryNoMatchTitle(typed),
            button: clear(),
          );
  }

  /// Details, at the END of the list: the counts and the names of the
  /// directories that did not answer, for whoever asks.
  List<Widget> _detailsAtEnd(int loaded, int shown) {
    final l10n = context.l10n, refused = results.refused;
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: MeTokens.of(context).secondaryText);
    return [
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2),
          child: TextButton.icon(
            key: const ValueKey('directory-details'),
            onPressed: () => setState(() => _details = !_details),
            icon: Icon(_details ? Icons.expand_less_rounded : Icons.expand_more_rounded),
            label: Text(l10n.bookingOpenDetails, style: quiet),
          ),
        ),
      ),
      if (_details)
        for (final (key, text) in [
          (
            const ValueKey('directory-loaded-count'),
            l10n.discoveryLoadedCount(loaded, shown, results.answered, results.sources.length),
          ),
          if (refused.isNotEmpty) (const ValueKey('directory-refused'), refused.join('\n')),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: MeSpace.s4),
            child: Text(text, key: key, style: quiet),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final kept = discoverSaved(ref);
    return LayoutBuilder(
      builder: (context, room) => _places(kept, MeColumns.fitting(context, room.maxWidth, least: MeColumns.wide)),
    );
  }

  /// The places [kept] lets through, source by source, in [columns] beside each other.
  Widget _places(DiscoverSaved kept, int columns) {
    final loaded = results.workspaces, shown = loaded.where(kept.shows).length;
    final held = <String>{};
    final order = <String>{
      for (final s in results.sources)
        for (final w in s.cards)
          if (kept.shows(w)) '${w.source}/${w.id}',
    }.toList();
    _shownRows = order.length;
    _selectedAt = widget.selected == null
        ? -1
        : order.indexOf('${widget.selected!.source}/${widget.selected!.id}');
    return ListView(
      controller: _scroll,
      padding: MePage.listPadding(context),
      children: [
        if (shown == 0) _nothing(savedOnly: kept.only),
        for (final s in results.sources) ...[
          if (results.sources.length > 1 && (s.cards.any(kept.shows) || s.status != SourceStatus.ready || s.more))
            MeHeading(_sourceLabel(s.origin), key: ValueKey('directory-source-${s.origin}')),
          ...MeColumns.lines([
            for (final w in s.cards)
              if (kept.shows(w) && held.add('${w.source}/${w.id}')) _row(w),
          ], columns),
          ?_footer(s),
        ],
        ?_moreSources(),
        ..._detailsAtEnd(loaded.length, shown),
      ],
    );
  }
}
