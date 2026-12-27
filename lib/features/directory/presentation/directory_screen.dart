// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/personal_home.dart';
import '../../../core/backend/personal_home_providers.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../auth/providers/auth_providers.dart';
import '../../workspace/presentation/business_kind_names.dart';
import '../domain/discovery_paging.dart';
import '../domain/public_workspace.dart';
import '../providers/discovery_listing_providers.dart';
import '../providers/discovery_search_providers.dart';
import '../providers/discovery_view_providers.dart';
import '../providers/saved_places_providers.dart';
import 'availability_search_action.dart';
import 'directory_link_dialog.dart';
import 'directory_map.dart';
import 'directory_pages.dart';
import 'discovery_list_view.dart';
import 'discovery_map_view.dart';
import 'discovery_narrowing.dart';
import 'discovery_nothing.dart';
import 'discovery_notices.dart';
import 'discovery_split.dart';
import 'map_disclosure_dialog.dart';
import 'public_read_refusal.dart';
import 'public_workspace_view.dart';

class DirectoryScreen extends ConsumerStatefulWidget {
  const DirectoryScreen({
    super.key,
    this.focusSearch = false,
    this.initialKind,
    this.onOpenPlace,
    this.tools = const [],
  });

  /// What else there is to find here beside the places: Me's classes.
  final List<BoardTool> tools;

  /// #4921 S7 -- opens a place the holder's way (Me: in the peek); null pushes its page.
  final void Function(BuildContext context, PublicWorkspace place)? onOpenPlace;

  /// #3554 — the kind Discover opens narrowed to (`?kind=`); one the app's
  /// catalogue does not know is ignored.
  final String? initialKind;

  /// The search box takes focus when the screen opens (#3545: Home sends a
  /// person here to type or look, never to an empty list).
  final bool focusSearch;
  @override
  ConsumerState<DirectoryScreen> createState() => _DirectoryState();
}

class _DirectoryState extends ConsumerState<DirectoryScreen> {
  final _search = TextEditingController();

  /// What was asked of every source: the words, the kind (#3554) and the
  /// facts (#2832). It is the session's: it is read from the search kept for
  /// it when the screen opens and written back when the person changes it, so
  /// a detail page and Back, or another tab and back, find it as it was.
  late DiscoveryFilter _filter;

  PublicWorkspace? _selected;

  @override
  void initState() {
    super.initState();
    final kept = ref.read(discoverySearchProvider);
    // #3554 — a kind Discover is opened narrowed to (`?kind=`) wins over the
    // one kept; one the app's catalogue does not know is ignored.
    _filter = discoverableBusinessKinds.contains(widget.initialKind)
        ? kept.filter.copyWith(kind: () => widget.initialKind)
        : kept.filter;
    _selected = kept.selected;
    _search.text = _filter.query;
  }

  /// One map per listing: it keeps its camera when the window crosses the
  /// split width, and a new search starts a new one.
  var _mapKey = GlobalKey(debugLabel: 'discovery-map');

  /// The list keeps its scroll when the map opens beside it or closes.
  final _listKey = GlobalKey(debugLabel: 'discovery-list');

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  DiscoveryListingProvider get _provider =>
      discoveryListingProvider(_filter);

  void _select(PublicWorkspace w) {
    ref.read(discoverySearchProvider.notifier).select(w);
    setState(() => _selected = w);
  }

  /// The list is the first face; the map is a disclosure behind the
  /// toggle. Before it first loads from a provider, the person is told who
  /// that provider is and what it receives, and nothing loads unless they
  /// choose the map.
  ///
  /// #3684 -- a map that cannot be opened says so: a failure on the way,
  /// or a provider no longer accepted, ends in a message, never in nothing.
  Future<void> _openMap() async {
    try {
      final view = ref.read(discoveryViewProvider.notifier);
      final services = ref.read(mapServicesProvider);
      final current = await ref.read(discoveryViewProvider.future);
      if (!mounted) return;
      if (current.accepts(services.identity)) {
        if (!await view.show(map: true)) _mapUnavailable();
        return;
      }
      final remembered = ref.read(savedPlacesNamespaceProvider).value != null;
      final accepted = await MapDisclosureDialog.ask(
        context,
        services: services,
        remembered: remembered,
      );
      if (accepted && mounted) await view.acceptMap();
    } on Object catch (e, st) {
      TraceLogger.instance.error(
        'directory',
        'the map could not be opened',
        error: e.runtimeType,
        stackTrace: st,
      );
      _mapUnavailable();
    }
  }

  void _mapUnavailable() {
    if (!mounted) return;
    AppSnack.error(context, context.l10n.directoryMapOpenFailed);
  }

  void _locate(PublicWorkspace w) {
    _select(w);
    unawaited(_openMap());
  }

  void _open(PublicWorkspace w) {
    _select(w);
    if (widget.onOpenPlace case final open?) return open(context, w);
    unawaited(
      publicWorkspacePage.open<void>(
        context,
        PublicWorkspaceView(workspace: w),
      ),
    );
  }

  /// The search emptied: the start of Discover again.
  void _clear() {
    _search.clear();
    _submit('');
  }

  /// A new search is a new listing: every source starts again at its
  /// first page, and the old listing's late answers are dropped.
  void _submit(String value) => _narrow(_filter.copyWith(query: value));

  /// #3554 — another kind is a new listing too, the words typed kept.
  void _chooseKind(String? kind) =>
      _narrow(_filter.copyWith(kind: () => kind));

  /// #2832 — so are the facts asked for: the words and the kind kept.
  void _chooseFacets(List<String> amenities, List<String> accessibility) =>
      _narrow(_filter.copyWith(amenities: amenities, accessibility: accessibility));

  void _narrow(DiscoveryFilter filter) {
    _show(filter);
    ref.read(discoverySearchProvider.notifier).filtered(filter);
  }

  /// Lists what [filter] asks for, from the first page on.
  void _show(DiscoveryFilter filter) => setState(() {
    _filter = filter;
    _selected = null;
    _mapKey = GlobalKey(debugLabel: 'discovery-map');
  });

  /// The search was changed from another page while this one stood open behind it: the words that found nothing in My
  /// places, or another account's empty search. What this screen asked for itself it shows already.
  void _follow(DiscoverySearchState? before, DiscoverySearchState now) {
    if (now.filter == before?.filter || now.filter == _filter) return;
    _search.text = now.filter.query;
    _show(now.filter);
  }

  Widget _map(List<PublicWorkspace> places) => DirectoryMap(
    key: _mapKey,
    workspaces: places,
    selected: _selected == null
        ? null
        : '${_selected!.source}/${_selected!.id}',
    onSelect: _select,
  );

  Widget _list(DiscoveryResults result, {required bool beside}) =>
      DiscoveryListView(
        key: _listKey,
        filter: _filter,
        results: result,
        selected: _selected,
        onView: _open,
        onLocate: _locate,
        nothing: _nothing(),
        revealSelected: beside,
      );

  Widget _nothing() => DiscoveryNothing(
    filter: _filter,
    savedOnly: discoverSaved(ref).only,
    onClear: _clear,
    onAllKinds: () => _chooseKind(null),
    onClearFacets: () => _chooseFacets(const [], const []),
  );

  /// Wide enough for both: the whole loaded list beside the map, 53:47.
  /// A place selected in either pane is the selection of both.
  Widget _split(DiscoveryResults result, List<PublicWorkspace> places) => Row(
    key: const ValueKey('directory-split'),
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: DiscoverySplit.listFlex,
        child: _list(result, beside: true),
      ),
      Expanded(
        key: const ValueKey('directory-map-pane'),
        flex: DiscoverySplit.mapFlex,
        child: MePanel(child: _map(places)),
      ),
    ],
  );

  /// Every source is asked again, and before them where the directory is: a
  /// declaration that could be read by now must not stay refused.
  void _askAgain() {
    ref
      ..invalidate(directoryHomeProvider)
      ..invalidate(_provider);
  }

  /// The directory could not be listed: one line with its Retry over the
  /// start of Discover, never a message on a blank page. A server that names
  /// no usable personal home says so (#2555): no other server is asked
  /// instead. A retry reads the declaration again, so a corrected one is seen.
  Widget _failure(Object error) {
    final l10n = context.l10n;
    return error is PersonalHomeUnavailable
        ? MeNotice(
            key: const ValueKey('directory-home-unavailable'),
            text: l10n.directoryHomeUnavailable,
            action: l10n.commonRetry,
            actionKey: const ValueKey('directory-home-retry'),
            onAction: _askAgain,
          )
        : ReadFailureBanner(
            key: const ValueKey('directory-portal-directory-unavailable-2'),
            error: error,
            refusal: publicReadRefusal(l10n, error),
            onRetry: _askAgain,
          );
  }

  /// With the map chosen: the split where it fits, and otherwise the map alone. With no place to show, the reason stands in
  /// place of the map.
  Widget _found(DiscoveryResults result) {
    final places = [...result.workspaces.where(discoverSaved(ref).shows)];
    return LayoutBuilder(
      builder: (context, room) => DiscoverySplit.fits(room.maxWidth)
          ? places.isEmpty
                ? _list(result, beside: false)
                : _split(result, places)
          : DiscoveryMapView(
              map: _map(places),
              results: result,
              places: places,
              selected: _selected,
              onSelect: _select,
              onOpen: _open,
              onRetry: _askAgain,
              nothing: _nothing(),
            ),
    );
  }

  /// #4072 -- registering a directory server is an operator's action: it
  /// stands behind the three dots with its full label, not as a sign of its
  /// own in a visitor's head of the page.
  /// #2343 -- the dialog opens on this device's own server: the one an
  /// operator most often wants listed. #2555 -- as the personal client names
  /// it, never the selected workspace's host.
  void _register() => unawaited(
    showTask<void>(
      context,
      size: TaskSize.standard,
      builder: (_) =>
          DirectoryLinkDialog(initial: ref.read(personalEndpointProvider)),
    ),
  );

  List<BoardTool> _tools(List<PublicWorkspace> listed) => [
    ...widget.tools,
    ?availabilitySearchTool(context, ref, listed: listed),
    if (ref.watch(authStateProvider).value != null)
      BoardTool.keyed(
        key: const ValueKey('directory-portal-register-directory'),
        icon: Icons.dns_outlined,
        label: context.l10n.portalRegisterDirectory,
        onPressed: _register,
      ),
  ];

  @override
  Widget build(BuildContext context) {
    ref.listen(discoverySearchProvider, _follow);
    final l10n = context.l10n, rows = ref.watch(_provider), services = ref.watch(mapServicesProvider);
    final map = ref.watch(discoveryViewProvider).value?.opensMap(services.identity) ?? false;
    // #4414 kept: _failure words the typed home refusal, else ReadFailureBanner
    final failed = rows.hasError && !rows.isLoading, result = failed ? null : rows.value;
    return MePage(
      title: l10n.meTabDiscover,
      search: MeSearch(
        typed: _search,
        leads: true,
        autofocus: widget.focusSearch,
        hint: l10n.meFindPlaceHint,
        fieldKey: const ValueKey('directory-portal-search-2'),
        clearKey: const ValueKey('directory-portal-search-clear'),
        // every directory answers a search, so it is sent and does not follow the letters
        ask: (label: l10n.portalSearch, key: const ValueKey('directory-portal-search'), send: _submit),
        onChanged: (typed) {
          if (typed.isEmpty && _filter.query.isNotEmpty) _submit('');
        },
      ),
      tools: _tools(result?.workspaces ?? const []),
      moreKey: const ValueKey('directory-advanced'),
      // over what is found: it stays chosen while a listing loads, finds nothing or fails
      narrowing: [
        DiscoveryNarrowing(
          filter: _filter,
          map: map,
          // the map asks first, as the Locate of a place does
          onMap: (toMap) => unawaited(toMap ? _openMap() : ref.read(discoveryViewProvider.notifier).show(map: false)),
          onKind: _chooseKind,
          onFacts: _chooseFacets,
        ),
      ],
      said: [
        if (failed) _failure(rows.error!),
        if (result != null) ...discoveryNotices(context, results: result, filter: _filter, onRetry: _askAgain),
      ],
      reading: rows.isLoading,
      child: result != null
          ? (map ? _found(result) : _list(result, beside: false))
          : failed
          ? MeNothing(icon: Icons.travel_explore_outlined, text: l10n.discoveryStartTitle, hint: l10n.discoveryStartBody)
          : const SizedBox.expand(),
    );
  }
}
