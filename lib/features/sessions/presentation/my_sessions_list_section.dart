// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 (studio S5) -- the person's classes in Me's own list: under the place bookings' tabs, period and business, a
// "Classes" part with each class of the tab, read from every host the account names (`mySessionsComposerProvider`,
// the read Next up uses). A host whose classes could not be read says so with its own Try again; a host of an older
// release, which has no such read, says nothing. Each row's act goes to the host it was read from
// (my_session_list_row.dart). A course the person is in is one entry (my_session_courses.dart). When neither the places nor
// the classes hold anything, the list's own empty sentence.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/me_kit/me_says.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../domain/my_sessions_list.dart';
import '../providers/my_sessions_providers.dart';
import 'my_session_courses.dart';
import 'my_session_list_row.dart';

/// The classes of [tab] in the period of [query], of every source or of [source] alone, and there of [workspaceId] alone;
/// [orElse] when the place bookings hold nothing either and every host answered with no class.
class MySessionsListSection extends ConsumerWidget {
  const MySessionsListSection({
    super.key,
    required this.query,
    required this.tab,
    this.source,
    this.workspaceId,
    this.orElse,
  });

  final HostQuery query;
  final MySessionsTab tab;
  final String? source;
  final String? workspaceId;
  final Widget? orElse;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final composed = ref.watch(shownMySessionsProvider(query));
    final now = ref.watch(clockProvider).now();
    if (composed == null) return orElse == null ? const SizedBox.shrink() : const _Reading();
    final shown = MySessionsSelection(composed, tab: tab, now: now, source: source, workspaceId: workspaceId);
    final failed = shown.failed;
    final courses = watchMyCourses(ref, composed, shown);
    // the dates of a course stand in its entry
    final folded = {for (final c in courses) ...c.dates};
    if (shown.entries.isEmpty && failed.isEmpty && courses.isEmpty) {
      if (shown.reading && orElse != null) return const _Reading();
      return orElse ?? const SizedBox.shrink();
    }
    final composer = ref.read(mySessionsComposerProvider(query).notifier);
    void again() => ref.invalidate(mySessionsComposerProvider(query));
    return Column(
      key: const ValueKey('my-sessions-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        MeHeading(l10n.sessionBookingTitle),
        for (final slot in failed)
          MeNotice(
            key: ValueKey('my-sessions-failed-${slot.installationId}'),
            text: l10n.mySessionsSourceFailed(slot.source.named(workspaceId) ?? l10n.myReservationsSourceUnnamed),
            action: l10n.commonRetry,
            onAction: () => composer.retry(slot.installationId),
          ),
        for (final c in courses)
          MyCourseEntry(
            key: ValueKey('my-course-${c.of.source}-${c.place.course.id}'),
            course: c,
            afterChange: again,
          ),
        for (final e in shown.entries)
          if (!folded.contains(e))
            if (shown.sourceOf(e.source) case final host?)
              MySessionListRow(
                key: ValueKey('my-session-${e.source}-${e.item.id}'),
                entry: e,
                host: host,
                afterChange: again,
              ),
        if (shown.hasMore)
          Center(
            child: TextButton(
              key: const ValueKey('my-sessions-load-more'),
              onPressed: composed.loadingMore ? null : () => composer.loadMore(only: source),
              child: Text(l10n.myReservationsLoadMore),
            ),
          ),
      ],
    );
  }
}

class _Reading extends StatelessWidget {
  const _Reading();

  @override
  Widget build(BuildContext context) => const Padding(
    key: ValueKey('my-sessions-reading'),
    padding: EdgeInsets.symmetric(horizontal: MeSpace.s4, vertical: MeSpace.s3),
    child: LinearProgressIndicator(minHeight: MeSpace.hair),
  );
}
