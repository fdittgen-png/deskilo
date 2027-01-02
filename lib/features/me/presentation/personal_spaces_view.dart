// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Me › My places (`/me/spaces`): every business my account names, read on my personal home
// (`my_personal_workspace_refs_v1`), each with its host and whether its membership is verified there. A failed read is not
// "no place": it says so and offers Try again. A place on another installation stays listed, honestly unverified, with no
// button it could not honour. With no place at all, Join and Discover lead and Create follows.
//
// The houses of an organisation stand first, under its name and in its order. The other places stand in the person's groups
// (Favorites, their own, Other), each in the sort they chose; a place is carried onto a group, or sent there with "Move to
// group…", and both are the same command. Groups, order and sort are kept on this device and survive a restart. Last come the
// places on the servers this device is linked to, each entered on its own server, and the made-up businesses this server shows
// to everybody (me_example_places.dart). The search and the views narrow what was
// loaded only.
//
// Managing this server's businesses (default, home site, environments, the platform's tools) stays on its own page, one tap
// away (`/me/spaces/manage`).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/looking_around/look_providers.dart';
import '../../../core/navigation/feature_sheets.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/board/board_tools.dart';
import '../../../core/ui/me_kit/me_columns.dart';
import '../../../core/ui/me_kit/me_narrow.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../directory/domain/discovery_paging.dart' show DiscoveryFilter;
import '../../directory/providers/discovery_search_providers.dart';
import '../../visits/domain/guest_participation.dart';
import '../../visits/presentation/my_visits_section.dart';
import '../../visits/providers/visits_providers.dart';
import '../../workspace/domain/organisation.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/providers/instance_providers.dart' show instanceResponsiblesProvider;
import '../../workspace/providers/organisation_providers.dart';
import '../../workspace/providers/workspace_host_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/linked_places.dart';
import '../application/organisation_places.dart';
import '../application/personal_spaces_view.dart';
import '../domain/my_spaces.dart';
import '../domain/personal_workspace_refs.dart';
import '../domain/space_pairs.dart';
import '../providers/me_providers.dart';
import '../providers/space_prefs_provider.dart';
import 'create_host_sheet.dart';
import 'linked_spaces_section.dart';
import 'me_example_places.dart';
import 'me_place.dart';
import 'me_places_group.dart';
import 'me_shell.dart' show MeTab;
import 'me_space_group_actions.dart';
import 'me_spaces_chrome.dart';
import 'me_ways_to_a_place.dart';
import 'personal_first_visit.dart';

/// The page under `/me/spaces` that manages this server's businesses.
const String personalSpacesManagePath = '/me/spaces/manage';

class PersonalSpacesView extends ConsumerStatefulWidget {
  const PersonalSpacesView({super.key});

  @override
  ConsumerState<PersonalSpacesView> createState() => _PersonalSpacesState();
}

class _PersonalSpacesState extends ConsumerState<PersonalSpacesView> {
  final _typed = TextEditingController();
  String _query = '';
  PersonalSpaceFilter _filter = PersonalSpaceFilter.all;
  bool _beside = true;

  /// Whether the page shows only some of the places: for the words typed, or for a view.
  bool get _narrowed => _query.trim().isNotEmpty || _filter != PersonalSpaceFilter.all;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // the person's own order and groups, never an empty layout in their place: the page waits for them, or says they
    // could not be read
    final prefsStandIn = readsStandIn(ref, [spacePrefsProvider]);
    if (prefsStandIn != null) return MePage(title: l10n.meMySpaces, child: prefsStandIn);
    final prefs = ref.watch(spacePrefsProvider).requireValue;
    final answer = ref.watch(personalWorkspaceRefsProvider), localRead = ref.watch(myWorkspacesProvider);
    final local = localRead.value ?? const <Workspace>[];
    final visits = ref.watch(myGuestVisitsProvider).value ?? const <GuestParticipation>[];
    // this server's own list could not be read: entry needs it, so the page says so beside what it could read
    final localFailure = localRead.hasValue ? null : localRead.error;
    // a failed read is never an empty list; a refresh keeps what was shown
    final failure = answer.isLoading ? null : answer.error;
    final loaded = failure != null ? null : refsOfCurrentAccount(answer);
    final linked = ref.watch(linkedServerSpacesProvider).value ?? const <LinkedServerSpaces>[]; // empty-ok: a server that did not answer says so among them
    // a place on a linked server is one of the person's like any other
    final some = loaded != null && !noSpaceAtAll(loaded, local, linked);
    return MePage(
      title: l10n.meMySpaces,
      about: loaded == null
          ? null
          : Text(
              _counted(l10n, loaded, local, linked, narrowed: some && _narrowed),
              key: const ValueKey('my-spaces-count'),
            ),
      moreKey: const ValueKey('my-spaces-more'),
      search: some
          ? MeSearch(
              typed: _typed,
              fieldKey: const ValueKey('my-spaces-search'),
              openKey: const ValueKey('my-spaces-search-open'),
              clearKey: const ValueKey('my-spaces-search-clear'),
              hint: l10n.meSpacesSearch,
              onChanged: (typed) => setState(() => _query = typed),
            )
          : null,
      tools: _tools(l10n, loaded?.refs ?? const [], some: some),
      narrowing: [if (some) _narrowing(l10n, prefs, personalSpaceRows(loaded, local, prefs: prefs))],
      said: [
        if (localFailure != null)
          ReadFailureBanner(
            key: const ValueKey('my-spaces-local-unavailable'),
            error: localFailure,
            onRetry: () => unawaited(ref.refresh(myWorkspacesProvider.future)),
          ),
        if (failure != null)
          ReadFailureBanner(
            key: const ValueKey('my-spaces-unavailable'),
            error: failure,
            // `refresh`, not `invalidate`: the retry rebuilds on the spot
            onRetry: () => unawaited(ref.refresh(personalWorkspaceRefsProvider.future)),
          ),
      ],
      reading: failure == null && loaded == null,
      child: loaded == null
          ? SizedBox.expand(key: failure == null ? const ValueKey('my-spaces-loading') : null)
          : _places(loaded, local, prefs, visits, linked),
    );
  }

  /// The ways to another place, and what is kept about them all. Without [some], the ways to one stand on the page.
  List<BoardTool> _tools(AppLocalizations l10n, List<PersonalWorkspaceRef> all, {required bool some}) {
    // read ahead, so Create knows whether there is a choice of server
    ref.watch(workspaceHostsProvider);
    final operates = ref.watch(instanceResponsiblesProvider).value?.isOperator ?? false;
    BoardTool tool(String key, IconData icon, String label, VoidCallback onPressed, [BoardToolPlace? place]) =>
        // recorder-key-exempt: every tool is keyed by its caller
        BoardTool.keyed(
          key: ValueKey(key),
          icon: icon,
          label: label,
          onPressed: onPressed,
          place: place ?? BoardToolPlace.menu,
        );
    return [
      if (some) ...[
        tool('my-spaces-join', Icons.qr_code_2_outlined, l10n.meJoinSpace, _join, BoardToolPlace.primary),
        tool('me-spaces-add-group', Icons.create_new_folder_outlined, l10n.meGroupAdd, () {
          unawaited(MeSpaceGroupActions(ref).add(context));
        }),
        tool('my-spaces-create', Icons.add_business_outlined, l10n.meCreateSpace, _create),
      ],
      if (all.any((r) => r.hostedHere && r.status != null))
        tool('my-spaces-manage', Icons.tune_rounded, l10n.mySpacesManage, () {
          unawaited(context.push(personalSpacesManagePath));
        }),
      // the installation's operator: its errors and where its forms' time goes, and which businesses may issue live
      // through a national channel
      if (operates) ...[
        tool('my-spaces-diagnostics', Icons.monitor_heart_outlined, l10n.diagnosticsTitle, () {
          unawaited(context.push(Routes.installationDiagnostics));
        }),
        tool('my-spaces-national-channels', Icons.verified_outlined, l10n.nationalChannelsTitle, () {
          unawaited(openFeatureSheet(context, ref, FeatureSheet.nationalChannels));
        }),
      ],
    ];
  }

  /// How many places the person has; while the page is [narrowed], how many of all are shown. A place they have left is none
  /// of theirs, but it is found when looking, so the narrowed page counts among all.
  String _counted(
    AppLocalizations l10n,
    PersonalWorkspaceRefs loaded,
    List<Workspace> local,
    List<LinkedServerSpaces> linked, {
    required bool narrowed,
  }) {
    final every = personalSpaceRows(loaded, local);
    if (!narrowed) {
      return l10n.mySpacesCount(
        _countOf([for (final row in every) if (!row.left) row], linkedPlaces(linked, present: true)),
      );
    }
    final shown = _countOf(
      personalSpaceRows(loaded, local, query: _query, filter: _filter),
      linkedPlaces(linked, query: _query, filter: _filter),
    );
    return l10n.mySpacesCountOf(shown, _countOf(every, linked));
  }

  /// How many places [rows] and those on linked servers are: a business and its test side are one.
  int _countOf(List<PersonalSpaceRow> rows, List<LinkedServerSpaces> linked) =>
      rows.length + [for (final server in linked) ...pairSides(server.spaces)].length;

  /// Every place again: the words and the view that narrowed the page are put away.
  void _showAll() {
    _typed.clear();
    setState(() {
      _query = '';
      _filter = PersonalSpaceFilter.all;
    });
  }

  /// To Discover, which asks for the words that found nothing here; without words it opens as it was left.
  void _lookInDiscover() {
    final words = _query.trim();
    if (words.isNotEmpty) ref.read(discoverySearchProvider.notifier).filtered(DiscoveryFilter(words));
    context.go(MeTab.discover.path);
  }

  void _join() => unawaited(context.push(Routes.onboardingJoin));

  void _create() => unawaited(CreateHostSheet.start(context, ref));

  /// The views of the places, and at the end of the line how they are ordered and laid out. [all] is every place, before
  /// anything narrows the page: the person's own order starts with it.
  Widget _narrowing(AppLocalizations l10n, SpacePrefs prefs, List<PersonalSpaceRow> all) => LayoutBuilder(
    builder: (context, room) => MeNarrowing(
      choice: MeChoice<PersonalSpaceFilter>(
        views: [
          for (final (filter, label) in [
            (PersonalSpaceFilter.all, l10n.mySpacesFilterAll),
            (PersonalSpaceFilter.active, l10n.mySpacesFilterActive),
            (PersonalSpaceFilter.requests, l10n.mySpacesFilterRequests),
            (PersonalSpaceFilter.history, l10n.mySpacesFilterHistory),
          ])
            (value: filter, label: label, key: ValueKey('my-spaces-filter-${filter.name}')),
        ],
        chosen: _filter,
        // recorder-key-exempt: each view has its own key
        onChosen: (filter) => setState(() => _filter = filter),
      ),
      end: [
        for (final named in const [true, false])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              MeSpacesSortMenu(
                sort: prefs.shownSort,
                named: named,
                onSort: (sort) => unawaited(
                  ref.read(spacePrefsProvider.notifier).setSort(
                    sort,
                    page: [
                      for (final group in personalSpaceGroups(all, prefs, keepEmpty: false))
                        for (final row in group.rows) row.key,
                    ],
                  ),
                ),
              ),
              // beside each other or not is a question only where two have room
              if (MeColumns.fitting(context, room.maxWidth, least: MeColumns.wide) > 1) ...[
                _layout('grid', l10n.mySpacesLayoutGrid, Icons.grid_view_outlined, Icons.grid_view_rounded, beside: true),
                _layout('list', l10n.mySpacesLayoutList, Icons.view_agenda_outlined, Icons.view_agenda, beside: false),
              ],
            ],
          ),
      ],
    ),
  );

  Widget _layout(String key, String label, IconData icon, IconData chosen, {required bool beside}) => IconButton(
    key: ValueKey('my-spaces-layout-$key'),
    tooltip: label,
    iconSize: MeSpace.s5,
    isSelected: _beside == beside,
    icon: Icon(icon),
    selectedIcon: Icon(chosen, color: MeTokens.of(context).accent),
    onPressed: () => setState(() => _beside = beside),
  );

  /// The places in their groups, those on linked servers, and my guest visits: on this page, never as a membership.
  Widget _places(
    PersonalWorkspaceRefs loaded,
    List<Workspace> local,
    SpacePrefs prefs,
    List<GuestParticipation> visits,
    List<LinkedServerSpaces> linked,
  ) {
    // a list of this server's places that could not be read is not an empty one: the page says that it failed, above
    final unread = !ref.watch(myWorkspacesProvider).hasValue;
    final l10n = context.l10n, nothing = noSpaceAtAll(loaded, local, linked);
    final rows = personalSpaceRows(loaded, local, prefs: prefs, query: _query, filter: _filter);
    final showVisits = _filter.showsVisits && visits.isNotEmpty;
    final elsewhere = linkedPlaces(linked, query: _query, filter: _filter);
    // empty-ok: an example is nobody's place, so one that could not be read is not missing among theirs
    final offer = _filter == PersonalSpaceFilter.all ? ref.watch(lookPlacesProvider).value : null;
    final examples = examplePlaces(offer, query: _query);
    final lines = [
      if (nothing && unread)
        const SizedBox.shrink()
      else if (nothing)
        MeNothing(
          key: const ValueKey('my-spaces-empty'),
          icon: Icons.meeting_room_outlined,
          text: l10n.meNoSpaceTitle,
          hint: l10n.meNoSpaceBody,
          button: MeWaysToAPlace(keys: 'my-spaces', onCreate: _create),
        )
      else if (rows.isEmpty && elsewhere.every((server) => server.spaces.isEmpty) && !showVisits)
        MeNothing(
          key: const ValueKey('my-spaces-no-match'),
          icon: Icons.search_off_rounded,
          text: l10n.mySpacesNoMatch,
          button: Wrap(
            alignment: WrapAlignment.center,
            spacing: MeSpace.s2,
            runSpacing: MeSpace.s1,
            children: [
              FilledButton(
                key: const ValueKey('my-spaces-no-match-clear'),
                onPressed: _showAll,
                child: Text(l10n.discoveryClearSearch),
              ),
              TextButton(
                key: const ValueKey('my-spaces-no-match-discover'),
                onPressed: _lookInDiscover,
                child: Text(l10n.mySpacesLookInDiscover),
              ),
            ],
          ),
        ),
      ..._groups([for (final row in rows) if (!row.left) row], personalSpaceRows(loaded, local, prefs: prefs), prefs),
      if ([for (final row in rows) if (row.left) row] case final past when past.isNotEmpty)
        MePlacesGroup(
          group: (id: MePlacesGroup.pastId, rows: past),
          prefs: prefs,
          beside: _beside,
          hold: false,
          place: (row) => MePlace(
            row: row,
            prefs: prefs,
            hosted: past.any((row) => row.main.host == PersonalSpaceHost.elsewhere),
            where: true,
          ),
        ),
      if (elsewhere.isNotEmpty) LinkedSpacesSection(servers: elsewhere, beside: _beside),
      if (showVisits) const MyVisitsSection(),
      if (examples.isNotEmpty) MeExamplePlaces(places: examples, beside: _beside),
    ];
    return ListView.builder(
      key: const ValueKey('my-spaces-list'),
      padding: MePage.listPadding(context),
      itemCount: lines.length,
      itemBuilder: (context, i) => lines[i],
    );
  }

  /// [rows] in the person's groups: every group while nothing narrows the page, so a place can be carried onto an empty
  /// one; Move up and down within the group as [ordered] (unfiltered) lays it out.
  List<Widget> _groups(List<PersonalSpaceRow> rows, List<PersonalSpaceRow> ordered, SpacePrefs prefs) {
    if (rows.isEmpty) return const [];
    final hosted = ordered.any((row) => row.main.host == PersonalSpaceHost.elsewhere);
    final where = {
      for (final row in ordered)
        if (row.main.local case final place?) (place.countryCode, place.currencyCode),
    }.length > 1;
    final all = ref.watch(myOrganisationsProvider).value ?? const <Organisation>[]; // empty-ok: unread, each house stands where the person put it
    final joinable = ref.watch(joinableHousesProvider).value ?? const <JoinableHouse>[]; // empty-ok: as above
    final (:organisations, :rest) = placesByOrganisation(rows, all, joinable: joinable);
    final unfiltered = {
      for (final g in personalSpaceGroups(placesByOrganisation(ordered, all, joinable: joinable).rest, prefs, keepEmpty: false))
        g.id: g.rows,
    };
    final narrowed = _query.trim().isNotEmpty || _filter != PersonalSpaceFilter.all;
    final hold = !WindowClass.of(context).atLeast(WindowClass.medium);
    return [
      for (final (:organisation, :houses) in organisations)
        MePlacesGroup(
          group: (id: organisationGroupId(organisation), rows: houses),
          organisation: organisation,
          others: !narrowed,
          prefs: prefs,
          beside: _beside,
          hold: hold,
          place: (row) => MePlace(row: row, prefs: prefs, hosted: hosted, where: true),
        ),
      for (final group in personalSpaceGroups(rest, prefs, keepEmpty: !narrowed))
        MePlacesGroup(
          group: group,
          prefs: prefs,
          beside: _beside,
          hold: hold,
          place: (row) => MePlace(
            row: row,
            prefs: prefs,
            hosted: hosted,
            where: where,
            move: _move(unfiltered, row, prefs),
            onMoveToGroup: () => unawaited(MeSpaceGroupActions(ref).pick(context, row.key)),
          ),
        ),
    ];
  }

  /// Moves [row] one place among those of its rank in its group; [groups] is the whole page, unfiltered. Only where the
  /// person's own order is kept or starts.
  PersonalSpaceMove? _move(Map<String, List<PersonalSpaceRow>> groups, PersonalSpaceRow row, SpacePrefs prefs) {
    if (!prefs.movable) return null;
    final scope = personalSpaceMoveScope(groups[personalSpaceGroupOf(row, prefs)] ?? const [], row, prefs);
    final page = [for (final rows in groups.values) for (final r in rows) r.key];
    final at = scope.indexOf(row.key), kept = ref.read(spacePrefsProvider.notifier);
    VoidCallback? step(int delta) {
      final to = at + delta;
      if (to < 0 || to >= scope.length) return null;
      return () => unawaited(kept.move(scope, row.key, delta, page: page));
    }

    return (up: step(-1), down: step(1));
  }
}
