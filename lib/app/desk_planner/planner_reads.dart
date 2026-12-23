// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the planner shows reads that have not all answered, at the desk and on a phone: the page stands, a thin line over it
// says that something is still being read, and what could not be read says so above the page with Try again for that read
// alone. An answer once read stays in place while it is read again.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/read_failure.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/time/workspace_calendar.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/read_failure_words.dart';
import '../../features/workspace/providers/operation_context_providers.dart' show workspaceContextProvider;

/// One read of the planner: what it has answered, and how the same read is asked again.
typedef PlannerRead = ({AsyncValue<Object?> value, VoidCallback again});

/// Whether [value] is still waited for the first time: running, with nothing read before.
bool firstRead(AsyncValue<Object?> value) => value.isLoading && !value.hasValue;

/// [read] without its earlier answer when the server has refused it since: what a person may no longer see leaves the
/// page ([ReadFailure.denied]). A read that failed for another reason, or that is running, keeps the answer it had.
AsyncValue<T> keptUnlessRefused<T>(AsyncValue<T> read) => switch (read.error) {
  final error? when classifyReadFailure(error) == ReadFailure.denied => read.unwrapPrevious(),
  _ => read,
};

/// The calendar of the business [workspaceId], null until it is known.
///
/// The one last read stays while the business is read again after a change of its row: the planner would otherwise
/// disappear at every such change. A refusal ends it, and another business's calendar never stands in.
WorkspaceCalendar? plannerCalendarOf(WidgetRef ref, String? workspaceId) {
  final read = ref.watch(workspaceContextProvider);
  final context = read.value;
  if (context == null || context.target.workspaceId != workspaceId) return null;
  final error = read.error;
  return error != null && classifyReadFailure(error) == ReadFailure.denied ? null : context.calendar;
}

/// [child], the planner as far as it is read, under the failures of its [reads] and the line that says one is running.
class PlannerReadFrame extends StatelessWidget {
  const PlannerReadFrame({required this.reads, required this.child, super.key});

  final List<PlannerRead> reads;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // A server that is away fails every read at once: the same words are said once, and Try again repeats those reads.
    final failed = <String, List<PlannerRead>>{};
    for (final read in reads) {
      if (read.value.error case final error? when !read.value.isLoading) {
        (failed[readFailureWords(l10n, error).text] ??= []).add(read);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final same in failed.values)
          ReadFailureBanner(
            error: same.first.value.error!,
            onRetry: () {
              for (final read in same) {
                read.again();
              }
            },
          ),
        Expanded(
          // the same place in the tree with and without a failure above it, so the page keeps where it is scrolled to
          key: const ValueKey('planner-frame'),
          child: Stack(
            children: [
              Positioned.fill(child: child),
              if (reads.any((r) => r.value.isLoading))
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  child: LinearProgressIndicator(
                    key: const ValueKey('planner-reading'),
                    semanticsLabel: l10n.sessionPlannerLoading,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
