// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2554 — Me › My spaces under the personal shell (`/me/spaces`): every
// workspace my account names, read on my personal home
// (`my_personal_workspace_refs_v1`, #2563), each with its host and whether
// its membership is verified there. A failed read is not "no space": it
// says so and offers Try again. A workspace on another installation stays
// listed, honestly unverified, with no Open it could not honour. With no
// space at all, Join and Discover lead and Create follows.
//
// C3 — visible filters (Requests and visits among them), a grid of cards
// at least 280 wide or a list, one card per test/production pair, the
// favourite heart and My review as separate actions, Move up/down instead
// of a drag, and my guest visits on the page.
//
// #4921 S4 -- the places sit in the person's groups (Favorites, their own, Other), each in the sort they chose; a
// place is carried onto a group, or sent there with "Move to group…", and both are the same command. Groups, order and
// sort are kept on this device and survive a restart.
//
// The search filters the loaded records only. Managing this server's spaces
// (default, home site, environments, the platform tools) stays on its own
// page, one tap away (`/me/spaces/manage`).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/feature_sheets.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/storage/space_prefs_store.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/theme/personal_theme.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/empty_state.dart';
import '../../../core/ui/form_kit.dart';
import '../../visits/domain/guest_participation.dart';
import '../../visits/presentation/my_visits_section.dart';
import '../../visits/providers/visits_providers.dart';
import '../../workspace/domain/workspace.dart';
import '../../workspace/providers/instance_providers.dart' show instanceResponsiblesProvider;
import '../../workspace/providers/workspace_host_providers.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../application/personal_spaces_view.dart';
import '../domain/personal_workspace_refs.dart';
import '../providers/me_providers.dart';
import '../providers/space_prefs_provider.dart';
import 'create_host_sheet.dart';
import 'me_places_group.dart';
import 'me_shell.dart';
import 'me_space_group_actions.dart';
import 'me_spaces_chrome.dart';
import 'personal_space_card.dart';

/// The page under `/me/spaces` that manages this server's spaces.
const String personalSpacesManagePath = '/me/spaces/manage';

class PersonalSpacesView extends ConsumerStatefulWidget {
  const PersonalSpacesView({super.key});

  @override
  ConsumerState<PersonalSpacesView> createState() => _PersonalSpacesState();
}

class _PersonalSpacesState extends ConsumerState<PersonalSpacesView> {
  final _search = TextEditingController();
  String _query = '';
  PersonalSpaceFilter _filter = PersonalSpaceFilter.all;
  bool _grid = true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// `refresh`, not `invalidate`: the retry rebuilds on the spot.
  void _retry() =>
      unawaited(ref.refresh(personalWorkspaceRefsProvider.future));

  /// Moves [row] one place among the cards of its rank in its group; [groups] is the whole page, unfiltered. Only where
  /// the person's own order is kept or starts.
  PersonalSpaceMove? _move(
    Map<String, List<PersonalSpaceRow>> groups,
    PersonalSpaceRow row,
    SpacePrefs prefs,
  ) {
    if (!prefs.movable) return null;
    final scope = personalSpaceMoveScope(groups[personalSpaceGroupOf(row, prefs)] ?? const [], row, prefs);
    final page = [for (final rows in groups.values) for (final r in rows) r.key];
    final at = scope.indexOf(row.key);
    final prefsNotifier = ref.read(spacePrefsProvider.notifier);
    VoidCallback? step(int delta) {
      final to = at + delta;
      if (to < 0 || to >= scope.length) return null;
      return () => unawaited(prefsNotifier.move(scope, row.key, delta, page: page));
    }

    return (up: step(-1), down: step(1));
  }

  /// The banners, then the page's state: reading, failed, empty, or the
  /// search and the filters over what was loaded.
  List<Widget> _status(
    BuildContext context, {
    required Object? localFailure,
    required Object? failure,
    required bool loading,
    required bool empty,
    required bool noMatch,
  }) {
    final sort = (ref.watch(spacePrefsProvider).value ?? SpacePrefs.empty).shownSort;
    final l10n = context.l10n;
    return [
      if (localFailure != null) ...[
        ReadFailureBanner(
          key: const ValueKey('my-spaces-local-unavailable'),
          error: localFailure,
          onRetry: () => unawaited(ref.refresh(myWorkspacesProvider.future)),
        ),
        const SizedBox(height: AppSpacing.sm),
      ],
      if (failure != null)
        ReadFailureBanner(
          key: const ValueKey('my-spaces-unavailable'),
          error: failure,
          onRetry: _retry,
        )
      else if (loading)
        const LinearProgressIndicator(key: ValueKey('my-spaces-loading'))
      else if (empty)
        EmptyState(
          key: const ValueKey('my-spaces-empty'),
          icon: Icons.meeting_room_outlined,
          title: l10n.meNoSpaceTitle,
          subtitle: l10n.meNoSpaceBody,
        )
      else ...[
        Row(
          children: [
            Expanded(
              child: AppTextField(
                key: const ValueKey('my-spaces-search'),
                controller: _search,
                label: l10n.meSpacesSearch,
                textInputAction: TextInputAction.search,
                onChanged: (q) => setState(() => _query = q),
              ),
            ),
            MeSpacesSortMenu(
              sort: sort,
              onSort: (s) => unawaited(ref.read(spacePrefsProvider.notifier).setSort(s)),
            ),
            IconButton(
              key: const ValueKey('me-spaces-add-group'),
              tooltip: l10n.meGroupAdd,
              icon: const Icon(Icons.create_new_folder_outlined),
              onPressed: () => unawaited(MeSpaceGroupActions(ref).add(context)),
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.sm),
        _Filters(
          selected: _filter,
          // recorder-key-exempt: a data callback; each chip is keyed
          onSelected: (f) => setState(() => _filter = f),
        ),
        const SizedBox(height: AppSpacing.md),
        if (noMatch)
          Padding(
            key: const ValueKey('my-spaces-no-match'),
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
            child: Text(
              l10n.mySpacesNoMatch,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: PersonalTheme.of(context).secondaryText,
              ),
            ),
          ),
      ],
    ];
  }

  /// #4921 S4 -- [rows] in the person's groups: every group while nothing narrows the page, so a place can be carried
  /// onto an empty one; Move up/down within the group as [ordered] (unfiltered) lays it out.
  List<Widget> _groups({
    required List<PersonalSpaceRow> rows,
    required List<PersonalSpaceRow> ordered,
    required SpacePrefs prefs,
    required int columns,
    required bool hold,
  }) {
    if (rows.isEmpty) return const [];
    final unfiltered = {
      for (final g in personalSpaceGroups(ordered, prefs, keepEmpty: false)) g.id: g.rows,
    };
    Widget card(PersonalSpaceRow row) => PersonalSpaceCard(
          row: row,
          prefs: prefs,
          move: _move(unfiltered, row, prefs),
          onMoveToGroup: () => unawaited(MeSpaceGroupActions(ref).pick(context, row.key)),
        );
    final narrowed = _query.trim().isNotEmpty || _filter != PersonalSpaceFilter.all;
    return [
      for (final g in personalSpaceGroups(rows, prefs, keepEmpty: !narrowed))
        MePlacesGroup(group: g, prefs: prefs, columns: columns, hold: hold, card: card),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final answer = ref.watch(personalWorkspaceRefsProvider);
    final localAsync = ref.watch(myWorkspacesProvider);
    final local = localAsync.value ?? const <Workspace>[];
    // #3749 — the person's own order and groups, never an empty layout in
    // their place: the page waits for them, or says they could not be read.
    final prefsStandIn = readsStandIn(ref, [spacePrefsProvider]);
    if (prefsStandIn != null) return Scaffold(body: prefsStandIn);
    final prefs = ref.watch(spacePrefsProvider).requireValue;
    final visits =
        ref.watch(myGuestVisitsProvider).value ?? const <GuestParticipation>[];
    // #1650 — this server's spaces could not be read: entry needs them, so
    // the page says so beside the references it could read.
    final localFailure = localAsync.hasValue ? null : localAsync.error;
    // A failed read is never an empty list; a refresh keeps what was shown.
    final failure = answer.isLoading ? null : answer.error;
    final loaded = failure != null ? null : refsOfCurrentAccount(answer);
    final all = loaded?.refs ?? const <PersonalWorkspaceRef>[];
    final ordered = loaded == null
        ? const <PersonalSpaceRow>[]
        : personalSpaceRows(loaded, local, prefs: prefs);
    final rows = loaded == null
        ? const <PersonalSpaceRow>[]
        : personalSpaceRows(
            loaded,
            local,
            prefs: prefs,
            query: _query,
            filter: _filter,
          );
    final showVisits = _filter.showsVisits && visits.isNotEmpty;
    final hostsHere = all.any((r) => r.hostedHere && r.status != null);

    final children = <Widget>[
      _Header(
        count: loaded == null ? null : all.length,
        grid: _grid,
        // recorder-key-exempt: a data callback; its two buttons are keyed
        onGrid: (grid) => setState(() => _grid = grid),
      ),
      const SizedBox(height: AppSpacing.md),
      ..._status(
        context,
        localFailure: localFailure,
        failure: failure,
        loading: loaded == null,
        empty: all.isEmpty && visits.isEmpty,
        noMatch: rows.isEmpty && !showVisits,
      ),
    ];

    final footer = <Widget>[
      // #1835 — my guest visits: on this page, never as a membership.
      if (showVisits) const MyVisitsSection(),
      const SizedBox(height: AppSpacing.lg),
      _Actions(empty: loaded != null && all.isEmpty),
      if (hostsHere)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('my-spaces-manage'),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, PersonalShellMetrics.minTarget),
            ),
            onPressed: () => context.push(personalSpacesManagePath),
            child: Text(l10n.mySpacesManage),
          ),
        ),
      const SizedBox(height: AppSpacing.xl),
    ];

    return Scaffold(
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: PersonalShellMetrics.contentMaxWidth,
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = _grid
                  ? personalSpaceColumns(
                      constraints.maxWidth - 2 * AppSpacing.screenGutter,
                    )
                  : 1;
              final lines = _groups(
                rows: rows,
                ordered: ordered,
                prefs: prefs,
                columns: columns,
                hold: !WindowClass.ofWidth(constraints.maxWidth).atLeast(WindowClass.medium),
              );
              return ListView.builder(
                key: const ValueKey('my-spaces-list'),
                padding: AppSpacing.gutterAll,
                itemCount: children.length + lines.length + footer.length,
                itemBuilder: (context, i) {
                  if (i < children.length) return children[i];
                  final l = i - children.length;
                  if (l < lines.length) {
                    return lines[l];
                  }
                  return footer[l - lines.length];
                },
              );
            },
          ),
        ),
      ),
    );
  }
}

/// The narrowest a card of the grid may be.
const double _cardMinWidth = 280;

/// How many cards of at least 280 fit side by side in [width]; one at
/// least, so a narrow window lists them.
@visibleForTesting
int personalSpaceColumns(double width) =>
    ((width + AppSpacing.md) / (_cardMinWidth + AppSpacing.md))
        .floor()
        .clamp(1, 4);

/// The title, the loaded count, and the grid/list choice.
class _Header extends StatelessWidget {
  const _Header({
    required this.count,
    required this.grid,
    required this.onGrid,
  });

  /// Null while nothing was loaded.
  final int? count;
  final bool grid;
  final ValueChanged<bool> onGrid;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final tokens = PersonalTheme.of(context);
    return Row(
      children: [
        Expanded(
          child: Text(l10n.meMySpaces, style: theme.textTheme.titleLarge?.strong),
        ),
        if (count case final count?)
          Text(
            l10n.mySpacesCount(count),
            key: const ValueKey('my-spaces-count'),
            style: theme.textTheme.labelLarge?.copyWith(
              color: tokens.secondaryText,
            ),
          ),
        const SizedBox(width: AppSpacing.sm),
        IconButton(
          key: const ValueKey('my-spaces-layout-grid'),
          tooltip: l10n.mySpacesLayoutGrid,
          isSelected: grid,
          icon: const Icon(Icons.grid_view_outlined),
          selectedIcon: const Icon(Icons.grid_view),
          onPressed: () => onGrid(true),
        ),
        IconButton(
          key: const ValueKey('my-spaces-layout-list'),
          tooltip: l10n.mySpacesLayoutList,
          isSelected: !grid,
          icon: const Icon(Icons.view_agenda_outlined),
          selectedIcon: const Icon(Icons.view_agenda),
          onPressed: () => onGrid(false),
        ),
      ],
    );
  }
}

/// The visible filters: every loaded space, or the ones in one state.
class _Filters extends StatelessWidget {
  const _Filters({required this.selected, required this.onSelected});

  final PersonalSpaceFilter selected;
  final ValueChanged<PersonalSpaceFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    String label(PersonalSpaceFilter f) => switch (f) {
      PersonalSpaceFilter.all => l10n.mySpacesFilterAll,
      PersonalSpaceFilter.active => l10n.mySpacesFilterActive,
      PersonalSpaceFilter.requests => l10n.mySpacesFilterRequests,
      PersonalSpaceFilter.history => l10n.mySpacesFilterHistory,
    };
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        for (final f in PersonalSpaceFilter.values)
          ChoiceChip(
            key: ValueKey('my-spaces-filter-${f.name}'),
            label: Text(label(f)),
            selected: f == selected,
            onSelected: (_) => onSelected(f),
          ),
      ],
    );
  }
}

/// Join and Discover lead while there is no space; Create follows.
class _Actions extends ConsumerWidget {
  const _Actions({required this.empty});

  final bool empty;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // #2562 C2c -- read ahead, so Create knows whether there is a choice.
    ref.watch(workspaceHostsProvider);
    const target = Size(0, PersonalShellMetrics.minTarget);
    final join = empty
        ? FilledButton.icon(
            key: const ValueKey('my-spaces-join'),
            style: FilledButton.styleFrom(minimumSize: target),
            icon: const Icon(Icons.qr_code_2_outlined),
            label: Text(l10n.meJoinSpace),
            onPressed: () => context.push(Routes.onboardingJoin),
          )
        : OutlinedButton.icon(
            key: const ValueKey('my-spaces-join'),
            style: OutlinedButton.styleFrom(minimumSize: target),
            icon: const Icon(Icons.qr_code_2_outlined),
            label: Text(l10n.meJoinSpace),
            onPressed: () => context.push(Routes.onboardingJoin),
          );
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        join,
        OutlinedButton.icon(
          key: const ValueKey('my-spaces-discover'),
          style: OutlinedButton.styleFrom(minimumSize: target),
          icon: const Icon(Icons.travel_explore_outlined),
          label: Text(l10n.mySpacesDiscover),
          onPressed: () => context.go(MeTab.discover.path),
        ),
        TextButton.icon(
          key: const ValueKey('my-spaces-create'),
          style: TextButton.styleFrom(minimumSize: target),
          icon: const Icon(Icons.add_business_outlined),
          label: Text(l10n.meCreateSpace),
          onPressed: () => unawaited(CreateHostSheet.start(context, ref)),
        ),
        // #4731 — the installation's operator: its errors and where its forms' time goes
        if (ref.watch(instanceResponsiblesProvider).value?.isOperator ?? false) ...[
          TextButton.icon(
            key: const ValueKey('my-spaces-diagnostics'),
            style: TextButton.styleFrom(minimumSize: target),
            icon: const Icon(Icons.monitor_heart_outlined),
            label: Text(l10n.diagnosticsTitle),
            onPressed: () => context.push(Routes.installationDiagnostics),
          ),
          // which businesses may issue live through a national channel, and the evidence for it
          TextButton.icon(
            key: const ValueKey('my-spaces-national-channels'),
            style: TextButton.styleFrom(minimumSize: target),
            icon: const Icon(Icons.verified_outlined),
            label: Text(l10n.nationalChannelsTitle),
            onPressed: () => openFeatureSheet(context, ref, FeatureSheet.nationalChannels),
          ),
        ],
      ],
    );
  }
}
