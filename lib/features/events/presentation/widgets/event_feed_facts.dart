// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../../core/i18n/money_format.dart';
import '../../domain/event_decision.dart';
import '../../domain/notification_feed.dart';
import '../../domain/validation_policy.dart';
import '../../domain/workspace_event.dart';

/// What one build of the feed reads, gathered once so the list, its rows
/// and its event tiles see the same values.
class EventFeedFacts {
  const EventFeedFacts({
    required this.filter,
    required this.groupingOn,
    required this.feed,
    required this.waiting,
    required this.matchingPending,
    required this.hiddenPending,
    required this.attentionCount,
    required this.names,
    required this.targets,
    required this.currency,
    required this.decisions,
    required this.policies,
    required this.myMemberId,
  });

  final NotificationFilterState filter;

  /// The regrouping flag; OFF forces the flat list whatever was persisted.
  final bool groupingOn;
  final List<FeedItem> feed;

  /// The requests that wait for somebody else, apart from what happened.
  final List<FeedItem> waiting;

  /// The events awaiting my decision that the category filter keeps.
  final List<WorkspaceEvent> matchingPending;

  /// How many decisions of mine the category filter leaves out.
  final int hiddenPending;

  /// The number of the button in the bar: what is to decide plus what is new.
  final int attentionCount;
  final Map<String, String> names;
  final Map<String, String> targets;
  final MoneyFormat currency;
  final Map<String, List<EventDecision>> decisions;
  final List<ValidationPolicy> policies;
  final String? myMemberId;

  FeedGrouping get grouping => groupingOn ? filter.grouping : FeedGrouping.none;

  /// How many chips of the filter are on: each category, the read state and the grouping. The order of the dates is no
  /// filter.
  int get chosenFilters =>
      filter.categories.length + (filter.read == ReadFilter.all ? 0 : 1) + (grouping == FeedGrouping.none ? 0 : 1);
}
