// SPDX-License-Identifier: AGPL-3.0-or-later







import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/help/help_hint.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/sectioned_page.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/booking_granularity.dart';
import '../../domain/booking_policies.dart';
import '../../domain/closure_day.dart';
import '../../domain/workspace_feature.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/capacity_kpi_card.dart';
import 'availability_actions.dart';
import 'availability_policies.dart';
import 'availability_sections.dart';

/// Owner-only availability editor (#127): which ISO weekdays (1=Mon..7=Sun,
/// stored in booking_rules) the workspace is open on, plus one-off closure
/// days. The server enforces both; this screen only edits the source of
/// truth. Each section is a widget of its own, the writes are
/// [AvailabilityActions] (#2494).
class AvailabilityScreen extends ConsumerWidget {
  const AvailabilityScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final weekdaysAsync = ref.watch(openWeekdaysProvider);
    final granularityAsync = ref.watch(bookingGranularityProvider);
    final closuresAsync = ref.watch(closureDaysProvider);
    // #3946 — a reload that failed is said, above the form that keeps the
    // last value; Try again repeats the reads that failed.
    final reads = <(AsyncValue<Object?>, void Function())>[
      (weekdaysAsync, () => ref.invalidate(openWeekdaysProvider)),
      (granularityAsync, () => ref.invalidate(bookingGranularityProvider)),
      (closuresAsync, () => ref.invalidate(closureDaysProvider)),
      (
        ref.watch(bookingPoliciesProvider),
        () => ref.invalidate(bookingPoliciesProvider),
      ),
    ];
    final failed = [
      for (final (value, retry) in reads)
        // #4414 kept: the failed reloads, shown above with ReadFailureBanner
        if (value.hasValue && value.hasError) (value, retry),
    ];

    return Scaffold(
      appBar: pageBar(context,
        title: l10n.availabilityTitle,
      ),
      body: switch ((weekdaysAsync, granularityAsync, closuresAsync)) {
        (
          // #3946 — a value being reloaded still shows: a choice made by
          // keyboard reloads the policies, and the form must keep its
          // controls (and the keyboard on them), not give way to a spinner.
          AsyncValue(value: final open?),
          AsyncValue(value: final granularity?),
          AsyncValue(value: final closures?),
        ) =>
          _AvailabilityPage(
            open: open,
            granularity: granularity,
            closures: closures,
            failed: failed,
          ),
        (AsyncError(:final error), _, _) ||
        (_, AsyncError(:final error), _) ||
        (_, _, AsyncError(:final error)) => ReadFailureBanner(
          error: error,
          onRetry: () => ref
            ..invalidate(openWeekdaysProvider)
            ..invalidate(bookingGranularityProvider)
            ..invalidate(closureDaysProvider),
        ),
        _ => const LoadingView(),
      },
    );
  }
}

/// The page once its three reads have a value: the sections of the opening hours and the booking rules,
/// under the notice of a reload that failed.
class _AvailabilityPage extends ConsumerWidget {
  const _AvailabilityPage({
    required this.open,
    required this.granularity,
    required this.closures,
    required this.failed,
  });

  final List<int> open;
  final BookingGranularity granularity;
  final List<ClosureDay> closures;

  /// The reloads that failed while the page keeps their last value, each with its retry.
  final List<(AsyncValue<Object?>, void Function())> failed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // #446: the working-day editor and the hours granularity are one
    // feature-flagged unit; off = the 8:00–17:00 defaults, silently.
    final features = ref.watch(enabledFeaturesSyncProvider);
    final workingHoursOn = features.contains(WorkspaceFeature.workingHours);
    final workHours = ref.watch(workHoursProvider).value ?? WorkHours.defaults;
    // #1274: generating a year's holidays is asked for, never assumed.
    final holidaysOn = features.contains(WorkspaceFeature.publicHolidays);
    // #600: the owner-configurable booking-behavior matrix.
    final policiesOn = features.contains(WorkspaceFeature.bookingPolicies);
    final policies =
        ref.watch(bookingPoliciesProvider).value ?? const BookingPolicies();
    final actions = AvailabilityActions(context, ref);
    final capacityShown =
        features.contains(WorkspaceFeature.capacityKpi) &&
        ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewAnalytics);
    return SectionedPage(
      id: 'availability',
      header: [
        // A slot that is always there: the form below keeps its
        // elements (and the keyboard on them) as the banner comes
        // and goes.
        KeyedSubtree(
          key: const ValueKey('availability-read-failure-slot'),
          child: failed.isEmpty
              ? const SizedBox.shrink()
              : ReadFailureBanner(
                  error: failed.first.$1.error!,
                  onRetry: () {
                    for (final (_, retry) in failed) {
                      retry();
                    }
                  },
                ),
        ),
        // The contextual how-to; gated inside the widget.
        const HelpHint(HelpHintId.availability),
      ],
      sections: [
        PageSection(
          id: 'weekdays',
          title: l10n.availabilityOpenWeekdays,
          help: HelpDot(
            l10n.availabilityTitle,
            anchor: AvailabilityHelpAnchor.availabilityOpenWeekdays,
          ),
          children: [
            AvailabilityWeekdays(
              actions: actions,
              open: open,
              headed: false,
            ),
          ],
        ),
        PageSection(
          id: 'granularity',
          title: l10n.availabilityGranularityTitle,
          description: l10n.availabilityGranularityDescription,
          help: HelpDot(
            l10n.availabilityTitle,
            anchor: AvailabilityHelpAnchor.availabilityGranularity,
          ),
          children: [
            AvailabilityGranularity(
              actions: actions,
              granularity: granularity,
              workingHoursOn: workingHoursOn,
              headed: false,
            ),
          ],
        ),
        if (workingHoursOn)
          PageSection(
            id: 'hours',
            title: l10n.availabilityWorkHoursTitle,
            description: l10n.availabilityWorkHoursDescription,
            help: HelpDot(
              l10n.helpTopicWorkingHours,
              anchor: AvailabilityHelpAnchor.availabilityWorkingHours,
            ),
            children: [
              AvailabilityWorkHours(
                actions: actions,
                workHours: workHours,
                granularity: granularity,
                headed: false,
              ),
            ],
          ),
        if (policiesOn) ...[
          PageSection(
            id: 'policies',
            title: l10n.featureBookingPoliciesTitle,
            help: HelpDot(
              l10n.featureBookingPoliciesTitle,
              anchor: AvailabilityHelpAnchor.availabilityPolicies,
            ),
            children: [
              AvailabilityPolicies(actions: actions, policies: policies),
            ],
          ),
          PageSection(
            id: 'limits',
            title: l10n.helpTopicBookingLimits,
            description: l10n.policyLimitsDesc,
            help: HelpDot(
              l10n.helpTopicBookingLimits,
              anchor: AvailabilityHelpAnchor.availabilityLimits,
            ),
            children: [
              AvailabilityLimits(actions: actions, policies: policies),
            ],
          ),
        ],
        PageSection(
          id: 'closures',
          title: l10n.availabilityClosureDays,
          help: HelpDot(
            l10n.helpTopicWorkingHours,
            anchor: AvailabilityHelpAnchor.availabilityClosureDays,
          ),
          children: [
            AvailabilityClosures(
              actions: actions,
              closures: closures,
              holidaysOn: holidaysOn,
              headed: false,
            ),
          ],
        ),
        // The figure is shown to whoever may see the analytics, where
        // the feature is on: the card asks the same of itself.
        if (capacityShown)
          PageSection(
            id: 'capacity',
            title: l10n.capacityKpiTitle,
            padded: true,
            children: const [CapacityKpiCard(framed: false)],
          ),
      ],
    );
  }
}
