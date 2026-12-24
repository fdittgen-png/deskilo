// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_hint.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/state/settled_value.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/controls_feed_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/controls_beside.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/event_decision.dart';
import '../../domain/notification_feed.dart';
import '../../domain/workspace_event.dart';
import '../../providers/attention_providers.dart';
import '../../providers/decided_here_provider.dart';
import '../../providers/event_providers.dart';
import '../../providers/notification_filter_providers.dart';
import '../event_labels.dart';
import '../feed_notes.dart';
import '../widgets/event_feed_facts.dart';
import '../widgets/event_feed_tile.dart';
import '../widgets/events_filter_bar.dart';
import '../widgets/note_row.dart';
import '../widgets/pending_decisions_section.dart';

/// The alerts of a space, in the order a person needs them: what they have to decide, over the whole width; what waits
/// for somebody else, folded; then ONE feed of messages and events by date. The filters and [links] come after it: at the
/// right of the feed at the desk, on a line of their own under it in a narrow room, always in reach. The filter choice
/// persists across app restarts. The server decides which events a person receives.
class EventsScreen extends ConsumerStatefulWidget {
  const EventsScreen({super.key, this.links = const []});

  /// The ways out of this page, given by the page that holds it.
  final List<Widget> links;

  @override
  ConsumerState<EventsScreen> createState() => _EventsScreenState();
}

class _EventsScreenState extends ConsumerState<EventsScreen> {
  @override
  void initState() {
    super.initState();
    // Only a visible Alerts surface acknowledges its displayed categories.
    // Inactive navigation branches stay mounted with their ticker disabled.
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeenIfShowing());
  }

  final _seenThisShowing = <NotificationCategory>{};

  /// Kept from the start: a widget that goes away may not ask for a provider any more.
  late final AlertsOnScreen _onScreen = ref.read(alertsOnScreenProvider.notifier);

  @override
  void dispose() {
    // after this frame: no provider may change while the tree is taken down
    final onScreen = _onScreen;
    WidgetsBinding.instance.addPostFrameCallback((_) => onScreen.show(showing: false));
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    WidgetsBinding.instance.addPostFrameCallback((_) => _markSeenIfShowing());
  }

  /// Called from build: the face marks seen the first frame it SHOWS.
  void _followTab() {
    ref.listen(attentionScopeProvider, (_, _) {
      _seenThisShowing.clear();
      WidgetsBinding.instance.addPostFrameCallback((_) => _markSeenIfShowing());
    });
    ref.listen(eventsProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _markSeenIfShowing());
    });
    ref.listen(notificationFilterProvider, (_, _) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _markSeenIfShowing());
    });
  }

  void _markSeenIfShowing() {
    if (!mounted) return;
    final showing = TickerMode.valuesOf(context).enabled;
    _onScreen.show(showing: showing);
    if (!showing) {
      _seenThisShowing.clear();
      return;
    }
    if (ref.read(eventsProvider) is! AsyncData) return;
    final scope = ref.read(attentionScopeProvider);
    final filter = ref.read(notificationFilterProvider).value;
    if (scope == null || filter == null || filter.read == ReadFilter.read) return;
    final categories = (filter.categories.isEmpty
        ? NotificationCategory.values.toSet() : filter.categories).difference(_seenThisShowing);
    if (categories.isEmpty) return;
    final newVisit = _seenThisShowing.isEmpty;
    _seenThisShowing.addAll(categories);
    if (categories.contains(NotificationCategory.messages) &&
        ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.memberNotifications)) {
      unawaited(ref.read(unreadNoteCountProvider.notifier).markAllSeen());
    }
    if (filter.categories.isEmpty) unawaited(ref.read(eventsSeenCutoffProvider.notifier).markOpened());
    unawaited(ref.read(updatesSeenProvider(scope).notifier).markOpened(categories: categories, newVisit: newVisit));
  }

  String _groupTitle(
    AppLocalizations l10n,
    FeedGrouping grouping,
    FeedGroup group,
    Map<String, String> names,
  ) {
    return switch (grouping) {
      FeedGrouping.type =>
        notificationCategoryLabel(l10n, group.key as NotificationCategory),
      FeedGrouping.date =>
        appFormatOf(context).dates(DateShape.weekdayDate).format(group.key as DateTime),
      FeedGrouping.user => names[group.key] ?? '',
      FeedGrouping.none => '',
    };
  }

  /// One group header (#598): the grouping symbol — one tap on it flips
  /// straight back to the flat list — followed by the group's name.
  Widget _groupHeader(
    BuildContext context,
    AppLocalizations l10n,
    FeedGrouping grouping,
    FeedGroup group,
    Map<String, String> names,
  ) {
    return Padding(
      padding: const EdgeInsets.only(
        left: AppSpacing.xs,
        top: AppSpacing.xs,
        right: AppSpacing.lg,
      ),
      child: Row(
        children: [
          IconButton(
            key: ValueKey('notif-ungroup-${group.id}'),
            tooltip: l10n.notifUngroup,
            onPressed: () => ref
                .read(notificationFilterProvider.notifier)
                .setGrouping(FeedGrouping.none),
            icon: Icon(feedGroupingIcon(grouping), size: 20),
          ),
          Expanded(
            child: Text(
              _groupTitle(l10n, grouping, group, names),
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyFeed(AppLocalizations l10n) => RefreshIndicator(
                onRefresh: () async => invalidateDecisionData(ref),
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: KitMetrics.emptyStateTop),
                      child: EmptyState(
                        icon: Icons.notifications_none_outlined,
                        title: l10n.eventsEmpty,
                      ),
                    ),
                    _hint,
                  ],
                ),
              );

  Widget _feedRow(BuildContext context, AppLocalizations l10n, FeedItem item, EventFeedFacts facts) =>
                  switch (item) {
                    NoteFeedItem(:final note, :final unread) => NoteRow(
                        key: ValueKey('note-${note.id}'),
                        note: note,
                        names: facts.names,
                        myMemberId: facts.myMemberId,
                        unread: unread,
                      ),
                    EventFeedItem(:final event, :final unread, :final count) =>
                      EventFeedTile(event: event, unread: unread, count: count, facts: facts),
                  };

  /// The feed's own how-to; it stays away by itself where tips are off.
  static const _hint = HelpHint(HelpHintId.events);

  /// What I have to decide; nothing at all while there is nothing. A category filter narrows the decisions as well, and
  /// then says how many it leaves out, so none is lost behind a filter set days ago.
  List<Widget> _decisions(AppLocalizations l10n, EventFeedFacts facts) => [
    if (facts.matchingPending.isNotEmpty) PendingDecisionsSection(pending: facts.matchingPending),
    if (facts.hiddenPending > 0)
      Align(
        alignment: AlignmentDirectional.centerStart,
        child: TextButton.icon(
          key: const ValueKey('events-decisions-hidden'),
          onPressed: () => ref.read(notificationFilterProvider.notifier).clearCategories(),
          icon: const Icon(Icons.filter_list_off),
          label: Text(l10n.eventsDecisionsHidden(facts.hiddenPending)),
        ),
      ),
  ];

  /// The requests that wait for somebody else, closed at first: the title says so in words, how many there are, and
  /// under it how many of them are new, because the number in the bar counts them.
  Widget _waitingForOthers(BuildContext context, AppLocalizations l10n, EventFeedFacts facts) {
    final fresh = facts.waiting.where((item) => item.unread).length;
    return ExpansionTile(
      key: const ValueKey('events-waiting'),
      leading: const Icon(Icons.schedule_outlined),
      title: Text(l10n.eventsWaitingForOthers(facts.waiting.length)),
      subtitle: fresh == 0 ? null : Text(l10n.eventsNewCount(fresh)),
      children: [for (final item in facts.waiting) _feedRow(context, l10n, item, facts)],
    );
  }

  /// The MIXED feed (#581): notes and events interleaved, date-sorted under
  /// the user's direction of choice — optionally folded into groups (#598).
  List<Widget> _entries(BuildContext context, AppLocalizations l10n, EventFeedFacts facts) {
    final grouping = facts.grouping;
    return [
      if (facts.waiting.isNotEmpty) _waitingForOthers(context, l10n, facts),
      for (final group in groupFeed(facts.feed, grouping, dayOf: ref.watch(businessDateOfProvider))) ...[
        if (grouping != FeedGrouping.none)
          _groupHeader(context, l10n, grouping, group, facts.names),
        for (final item in group.items) _feedRow(context, l10n, item, facts),
      ],
      if (facts.feed.isEmpty && facts.filter.narrows)
        Padding(
          padding: AppSpacing.lgAll,
          child: Text(
            l10n.uxAlertsFilterEmpty,
            key: const ValueKey('notes-filter-empty'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
    ];
  }

  /// The requests that still wait, apart from what has happened. Mine to decide are not in the feed any more here.
  static (List<FeedItem>, List<FeedItem>) _split(List<FeedItem> feed) {
    bool waits(FeedItem item) => item is EventFeedItem && item.event.isPending;
    return (feed.where(waits).toList(), feed.where((item) => !waits(item)).toList());
  }

  Widget _refreshable(List<Widget> children) => RefreshIndicator(
    onRefresh: () async => invalidateDecisionData(ref),
    child: ListView(physics: const AlwaysScrollableScrollPhysics(), children: children),
  );

  @override
  Widget build(BuildContext context) {
    _followTab();
    final l10n = context.l10n;
    final eventsAsync = ref.watch(eventsProvider);
    final names = ref.watch(eventNamesProvider).value ?? const {};
    final targets = ref.watch(targetNamesProvider).value ?? const {};
    final myMember = ref.watch(myMemberProvider).value;
    final decisions = ref.watch(eventDecisionsProvider).value ??
        const <String, List<EventDecision>>{};
    final policies = ref.watch(validationPoliciesProvider).value ?? const [];
    // empty-ok: until the server has said who can decide, nobody is offered their own request
    final alone = ref.watch(decisionOverviewProvider).settled?.alone ?? const <String>{};
    final currency = appFormatOf(context).moneyIn(ref.watch(currentWorkspaceProvider).value?.currencyCode);
    // #687 — MESSAGES ARE NOT NOTIFICATIONS ANY MORE.
    //
    // They were mixed into this feed because there was nowhere else for
    // them. Now there is a messaging centre, and a message in two places
    // is a message you can mark read in one and still see unread in the
    // other. It also counted what YOU sent, which is an inbox reporting
    // your own outbox.
    //
    // #687 — BROADCASTS STAY, the direct exchange left. A broadcast is a
    // fan-out to whoever is an admin at READ time: no recipient, no
    // thread, nowhere in the messaging centre to live. Emptying this
    // list outright would have made it vanish from the app.
    final unreadIds =
        ref.watch(unreadNoteIdsProvider).value ?? const <String>{};
    final notes = broadcastsForFeed(ref);
    // #581 — the persisted filter and the previous-visit stamp that
    // "new" events are measured against.
    final filter = ref.watch(notificationFilterProvider).value ??
        const NotificationFilterState();
    final scope = ref.watch(attentionScopeProvider);
    final seenBefore = scope == null ? ref.watch(eventsSeenCutoffProvider).value
        : ref.watch(updatesSeenProvider(scope)).value?.visitCutoff;
    // #598 — the regrouping axis; the flag OFF forces the flat list
    // even when an older persisted choice still says otherwise.
    final groupingOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.notificationGrouping);

    EventFeedFacts? facts;
    if (eventsAsync case AsyncData(value: final all) when all.isNotEmpty || notes.isNotEmpty) {
      final asked = eventsAwaitingDecisionBy(myMember, all,
          policies: policies, decisions: decisions, alone: alone);
      // what was decided here stands nowhere until the lists say what became of it
      ref.watch(decidedHereProvider);
      final decided = ref.read(decidedHereProvider.notifier);
      final pendingForMe = [
        for (final event in asked)
          if (!decided.holds(event.id, all, decisions)) event,
      ];
      final feed = buildNotificationFeed(
        events: all
            .where((e) => !asked.contains(e))
            .toList(),
        notes: notes,
        unreadNoteIds: unreadIds,
        eventsSeenBefore: seenBefore,
        seenForCategory: scope == null ? null : ref.watch(updatesSeenProvider(scope)).value?.visitFor,
        filter: filter,
      );
      final (waiting, happened) = _split(feed);
      final matchingPending = pendingForMe.where((event) => filter.categories.isEmpty ||
          filter.categories.contains(categoryOfEvent(event))).toList();
      facts = EventFeedFacts(
        filter: filter,
        groupingOn: groupingOn,
        feed: happened,
        waiting: waiting,
        matchingPending: matchingPending,
        hiddenPending: pendingForMe.length - matchingPending.length,
        attentionCount: ref.watch(shownAttentionProvider).total,
        names: names,
        targets: targets,
        currency: currency,
        decisions: decisions,
        policies: policies,
        myMemberId: myMember?.id,
      );
    }
    // NO SCAFFOLD, no app bar of its own (#702): the feed is one face
    // of the inbox, which owns the bar above it — the same arrangement
    // the member directory has had since #230.
    //
    // Its two app-bar actions went with it. The sort toggle moved down
    // to the read-state line, beside the chips it belongs with; the
    // unread action was a DUPLICATE of the chip sitting inches away —
    // it existed because the bell used to land you here with the chips
    // possibly scrolled off, and the bell is gone.
    return LayoutBuilder(
      builder: (context, box) {
        final shown = facts;
        if (shown != null && ControlsBesideMetrics.fits(box)) {
          return ControlsFeedBody(
            controls: _decisions(l10n, shown),
            feed: ControlsBeside(
              id: 'events',
              atEnd: true,
              controls: [EventsFilterColumn(facts: shown, links: widget.links), _hint],
              content: _refreshable(_entries(context, l10n, shown)),
            ),
          );
        }
        final body = switch (eventsAsync) {
          _ when shown != null => _refreshable([
            ..._decisions(l10n, shown),
            ..._entries(context, l10n, shown),
            _hint,
          ]),
          AsyncData() => _emptyFeed(l10n),
          // #4017 — what failed is said, with Retry.
          AsyncError(:final error) => Center(
              child: ReadFailureBanner(
                error: error,
                onRetry: () => ref.invalidate(eventsProvider),
              ),
            ),
          _ => const LoadingView(),
        };
        // Under the feed and not at its end: a long feed would put the filter out of reach.
        return Column(
          children: [
            Expanded(child: MediaQuery.removePadding(context: context, removeBottom: true, child: body)),
            EventsFilterLine(facts: shown, links: widget.links, room: box.maxHeight),
          ],
        );
      },
    );
  }
}
