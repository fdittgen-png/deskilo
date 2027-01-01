// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The two lists behind the figures on classes: the classes of the coming days with their places, and the running passes
// that end soon. Both only read. A class opens its roster; a pass opens nothing here.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/ui/kit/master_list_page.dart';
import '../../../core/ui/kit/records_table.dart';
import '../../../core/ui/loading_view.dart';
import '../../workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;
import '../domain/session_analysis_lists.dart';
import '../providers/session_analysis_providers.dart';

/// What the table shows of [read]: its rows, that it is being read, or that it failed.
RecordsState _stateOf(AsyncValue<Object> read) => switch (read) {
  AsyncData() => RecordsState.ready,
  AsyncError() => RecordsState.failed,
  _ => RecordsState.loading,
};

/// The classes of the coming days, the earliest first, each with the places taken of those it has.
class ClassesAheadScreen extends ConsumerWidget {
  const ClassesAheadScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = ref.watch(appFormatProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null) {
      return MasterListPage(
        title: l.classesAheadTitle,
        actions: [HelpDot(l.classesAheadTitle, anchor: HelpAnchor.workspaceOverview)],
        table: const LoadingView(),
      );
    }
    final read = ref.watch(classesAheadProvider(workspaceId)).settledRead;
    String starts(ClassAhead c) =>
        '${format.dates(DateShape.weekdayMonthDay).format(format.wall(c.startsAt))} · ${format.time(c.startsAt)}';
    String places(ClassAhead c) => l.overviewClassPlacesOf(format.number(c.taken), format.number(c.places));
    return MasterListPage(
      title: l.classesAheadTitle,
      actions: [HelpDot(l.classesAheadTitle, anchor: HelpAnchor.workspaceOverview)],
      intro: switch (read.value?.days) {
        final days? => l.overviewClassPlacesDefinition(days),
        null => null,
      },
      table: RecordsTable<ClassAhead>(
        tableId: 'classes-ahead',
        rows: read.value?.classes ?? const [], // empty-ok: the table shows loading or failed while it is not read
        state: _stateOf(read),
        error: read.error,
        onRetry: () => ref.invalidate(classesAheadProvider(workspaceId)),
        keyOf: (c) => c.sessionId,
        nameOf: (c) => c.service,
        searchText: (c) => c.service,
        onOpen: (c) => context.push(Routes.sessionRosterOf(c.sessionId)),
        empty: Center(child: Text(l.classesAheadEmpty, key: const ValueKey('classes-ahead-empty'))),
        initialQuery: const RecordsQuery(sortColumn: 'starts'),
        columns: [
          RecordColumn(
            id: 'starts',
            label: l.classesAheadColStarts,
            kind: RecordColumnKind.date,
            flex: 2,
            hideable: false,
            sortKey: (c) => c.startsAt,
            cell: (_, c) => Text(starts(c)),
          ),
          RecordColumn(
            id: 'class',
            label: l.classesAheadColClass,
            rank: 0,
            flex: 3,
            sortKey: (c) => c.service,
            cell: (_, c) => Text(c.service, overflow: TextOverflow.ellipsis),
          ),
          RecordColumn(
            id: 'places',
            label: l.classesAheadColPlaces,
            kind: RecordColumnKind.number,
            rank: 0,
            sortKey: (c) => c.taken,
            cell: (_, c) => Text(places(c)),
          ),
        ],
        cardBuilder: (context, c) => ListTile(
          key: ValueKey('class-ahead-${c.sessionId}'),
          title: Text(c.service),
          subtitle: Text('${starts(c)}\n${places(c)}'),
        ),
      ),
    );
  }
}

/// The passes that end soon: whose they are, which pass, what is left of it and its last day.
class PassesEndingScreen extends ConsumerWidget {
  const PassesEndingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final format = ref.watch(appFormatProvider);
    final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
    if (workspaceId == null) {
      return MasterListPage(
        title: l.overviewPassesEnding,
        actions: [HelpDot(l.overviewPassesEnding, anchor: HelpAnchor.workspaceOverview)],
        table: const LoadingView(),
      );
    }
    final read = ref
        .watch(passesEndingProvider(workspaceId))
        .shownRead(keep: ref.watch(keepsShownPeopleProvider));
    // a pass not counted in classes is here for its last day, one without a last day for its classes
    String left(PassEnding p) => switch (p.sessionsLeft) {
      final n? => l.passesEndingClassesLeft(n),
      null => l.passesEndingNotCounted,
    };
    String until(PassEnding p) => switch (p.validUntil) {
      final day? => format.calendarDay(day),
      null => l.passesEndingNoLastDay,
    };
    return MasterListPage(
      title: l.overviewPassesEnding,
      actions: [HelpDot(l.overviewPassesEnding, anchor: HelpAnchor.workspaceOverview)],
      intro: switch (read.value) {
        PassesEnding(:final maxSessions, :final maxDays) => l.overviewPassesEndingRule(maxSessions, maxDays),
        null => null,
      },
      table: RecordsTable<PassEnding>(
        tableId: 'passes-ending',
        rows: read.value?.passes ?? const [], // empty-ok: the table shows loading or failed while it is not read
        state: _stateOf(read),
        error: read.error,
        onRetry: () => ref.invalidate(passesEndingProvider(workspaceId)),
        keyOf: (p) => p.entitlementId,
        nameOf: (p) => p.name,
        searchText: (p) => '${p.name} ${p.pass}',
        onOpen: (_) {},
        empty: Center(child: Text(l.passesEndingEmpty, key: const ValueKey('passes-ending-empty'))),
        initialQuery: const RecordsQuery(sortColumn: 'until'),
        columns: [
          RecordColumn(
            id: 'name',
            label: l.refFacetPerson,
            flex: 3,
            hideable: false,
            sortKey: (p) => p.name,
            cell: (_, p) => Text(p.name, overflow: TextOverflow.ellipsis),
          ),
          RecordColumn(
            id: 'pass',
            label: l.passesEndingColPass,
            rank: 2,
            flex: 3,
            sortKey: (p) => p.pass,
            cell: (_, p) => Text(p.pass, overflow: TextOverflow.ellipsis),
          ),
          RecordColumn(id: 'left', label: l.passesEndingColLeft, kind: RecordColumnKind.number, rank: 0, flex: 2, cell: (_, p) => Text(left(p))),
          RecordColumn(
            id: 'until',
            label: l.bookPeriodsTo,
            kind: RecordColumnKind.date,
            rank: 1,
            flex: 2,
            // a pass without a last day comes after the dated ones
            sortKey: (p) => p.validUntil ?? DateTime(9999),
            cell: (_, p) => Text(until(p)),
          ),
        ],
        cardBuilder: (context, p) => ListTile(
          key: ValueKey('pass-ending-${p.entitlementId}'),
          title: Text(p.name),
          subtitle: Text('${p.pass}\n${left(p)} · ${until(p)}'),
        ),
      ),
    );
  }
}
