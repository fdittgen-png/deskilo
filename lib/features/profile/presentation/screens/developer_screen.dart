// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../core/app_info.dart';
import '../../../../core/files/file_saver.dart';
import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/kit/progress_mark.dart';
import '../../../../core/ui/kit/read_only_chip.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../reservations/domain/reservation_export.dart';
import '../../../reservations/providers/reservation_providers.dart';
import '../../../workspace/domain/workspace_permission.dart';
import '../../../workspace/providers/workspace_providers.dart';

/// Developer mode's trace viewer (#144): the always-on error trace,
/// newest first, with export-to-file sharing and clear. Local diagnostics
/// only — reachable by every user who flips the settings toggle.
class DeveloperScreen extends ConsumerStatefulWidget {
  const DeveloperScreen({super.key});

  @override
  ConsumerState<DeveloperScreen> createState() => _DeveloperScreenState();
}

class _DeveloperScreenState extends ConsumerState<DeveloperScreen> {
  /// The reservation dump reads the whole table, which on a busy
  /// workspace is not instant. Without this the tile looks inert and
  /// gets tapped again.
  bool _exporting = false;

  Future<void> _export() async {
    final l10n = context.l10n;
    final logger = ref.read(traceLoggerProvider);
    final save = ref.read(fileSaverProvider);
    try {
      // #791 — stamp the export with WHOSE app it is. A trace almost
      // never gets read on the device that wrote it: the member who could
      // not check in exports theirs and sends the file on, and an
      // unlabelled wall of timestamps cannot be matched to the report,
      // the workspace, or the build it came from.
      final content = await logger.exportContent(header: [
        'DesKilo trace',
        'app: ${ref.read(appVersionProvider).value ?? 'unknown'}',
        'workspace: ${ref.read(currentWorkspaceProvider).value?.id ?? '-'}',
        'member: ${ref.read(myMemberProvider).value?.id ?? '-'}',
        'exported: ${ref.read(realClockProvider).now().toIso8601String()}',
      ]);
      final stamp = DateFormat('yyyyMMdd-HHmm').format(ref.read(realClockProvider).now());
      final path = await save(
        bytes: utf8.encode(content),
        fileName: 'deskilo-trace-$stamp.log',
      );
      if (!mounted) return;
      if (path == null) {
        AppSnack.error(context, l10n.commonSaveFailed);
      } else {
        AppSnack.success(
          context,
          l10n.commonSavedTo(path),
        );
      }
    } on Object catch (e, st) {
      logger.error('developer', 'trace export failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
    }
  }

  /// #677 — every reservation the workspace holds, past, present and
  /// future, as raw CSV.
  ///
  /// Deliberately separate from the trace export beside it: a trace says
  /// what the APP did, and most booking bugs are about what the DATA
  /// says. Having only the first is why "it says the seat is taken and
  /// it is not" has been unanswerable from a bug report alone.
  Future<void> _exportReservations() async {
    final l10n = context.l10n;
    final logger = ref.read(traceLoggerProvider);
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    setState(() => _exporting = true);
    try {
      // #1310 S0 — /developer is reachable by every member by design
      // (#144), and this writes one file of everybody's presence history.
      // It crosses no RLS boundary (reservations_select is is_member_of),
      // but a bulk export is exactly what exportData governs: without it
      // the file carries only the exporter's own bookings, so the
      // bug-report use case (#677) survives without the bulk channel.
      final mine = !ref
          .read(myPermissionsProvider)
          .contains(WorkspacePermission.exportData);
      final myMemberId = ref.read(myMemberProvider).value?.id;
      final all = await ref
          .read(reservationRepositoryProvider)
          .fetchAllForExport(workspace.id);
      final content = buildReservationExportCsv(
        reservations: [
          for (final r in all)
            if (!mine || r.memberId == myMemberId) r,
        ],
        generatedAt: ref.read(realClockProvider).now(),
        workspaceId: workspace.id,
      );
      final stamp =
          DateFormat('yyyyMMdd-HHmm').format(ref.read(realClockProvider).now());
      final path = await ref.read(fileSaverProvider)(
        bytes: utf8.encode(content),
        fileName: 'deskilo-reservations-$stamp.csv',
      );
      if (!mounted) return;
      setState(() => _exporting = false);
      if (path == null) {
        AppSnack.error(context, l10n.commonSaveFailed);
      } else {
        AppSnack.success(
          context,
          l10n.commonSavedTo(path),
        );
      }
    } on Object catch (e, st) {
      logger.error('developer', 'reservation export failed',
          error: e, stackTrace: st);
      if (!mounted) return;
      setState(() => _exporting = false);
      AppSnack.error(
        context,
        l10n.workspaceGenericError,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final logger = ref.watch(traceLoggerProvider);
    return Scaffold(
      appBar: pageBar(context,
        title: l10n.developerTitle,
        actions: [
          IconButton(
            key: const ValueKey('developer-export'),
            icon: const Icon(Icons.ios_share),
            tooltip: l10n.developerExport,
            onPressed: _export,
          ),
          IconButton(
            key: const ValueKey('developer-clear'),
            icon: const Icon(Icons.delete_outline),
            tooltip: l10n.developerClear,
            onPressed: () => ref.read(traceLoggerProvider).clear(),
          ),
          // #1393 — what the three shapes mean, why a trace is per
          // device, and what an export deliberately does not carry.
          HelpDot(
            l10n.helpTopicTrace,
            anchor: HelpAnchor.advancedTroubleshooting,
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            key: const ValueKey('developer-export-reservations'),
            leading: _exporting
                ? const ProgressMark()
                : const Icon(Icons.table_view_outlined),
            title: Text(
              l10n.developerExportReservations,
            ),
            subtitle: Text(
              ref
                      .watch(myPermissionsProvider)
                      .contains(WorkspacePermission.exportData)
                  ? (l10n.developerExportReservationsHint)
                  : (l10n.developerExportReservationsOwnHint),
            ),
            onTap: _exporting ? null : _exportReservations,
          ),
          const Divider(height: 1),
          Expanded(
            child: StreamBuilder<void>(
              stream: logger.changes,
              builder: (context, _) => _TraceTable(entries: logger.entries),
            ),
          ),
        ],
      ),
    );
  }
}

/// #4795 -- the trace as a records table, newest first (cards on a phone):
/// the level's chips narrow it, a row opens its error and stack.
class _TraceTable extends StatelessWidget {
  const _TraceTable({required this.entries});

  final List<TraceEntry> entries;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return RecordsTable<TraceEntry>(
      tableId: 'developer-trace',
      rows: entries,
      keyOf: (e) => '${e.ts.microsecondsSinceEpoch}-${identityHashCode(e)}',
      searchText: (e) => '${e.area} ${e.message} ${e.error ?? ''}',
      onOpen: (e) => TraceEntryDetails.open(context, e),
      empty: Center(child: Text(l10n.developerEmpty)),
      chips: [
        RecordChip(
          id: 'errors',
          label: l10n.developerFilterErrors,
          keeps: (e) => e.level == TraceLevel.error,
        ),
        RecordChip(
          id: 'warnings',
          label: l10n.developerFilterWarnings,
          keeps: (e) => e.level == TraceLevel.warn || e.level == TraceLevel.error,
        ),
      ],
      columns: [
        RecordColumn(
          id: 'message',
          label: l10n.developerColumnMessage,
          flex: 5,
          hideable: false,
          cell: (context, e) => Row(
            children: [
              _LevelIcon(level: e.level),
              const SizedBox(width: AppSpacing.sm),
              Expanded(child: Text(e.message, overflow: TextOverflow.ellipsis)),
            ],
          ),
        ),
        RecordColumn(
          id: 'area',
          label: l10n.developerColumnArea,
          flex: 2,
          sortKey: (e) => e.area,
          cell: (_, e) => Text(e.area, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'time',
          label: l10n.measureDimensionTime,
          flex: 2,
          sample: '0000-00-00 00:00:00',
          sortKey: (e) => e.ts,
          cell: (_, e) => Text(_traceTime(e.ts)),
        ),
      ],
      cardBuilder: (context, e) => _TraceTile(entry: e),
    );
  }
}

/// A trace entry's error and the first lines of its stack, selectable.
@visibleForTesting
class TraceEntryDetails extends StatelessWidget {
  const TraceEntryDetails({required this.entry, super.key});

  final TraceEntry entry;

  /// The entry: its message, then its area, its error and its stack.
  static Future<void> open(BuildContext context, TraceEntry entry) =>
      showAppDialog<void>(
        context: context,
        builder: (dialog) => AlertDialog(
          scrollable: true,
          title: Text(entry.message),
          content: TraceEntryDetails(entry: entry),
          actions: [
            FilledButton(
              key: const ValueKey('developer-entry-close'),
              onPressed: () => Navigator.of(dialog).pop(),
              child: Text(dialog.l10n.commonClose),
            ),
          ],
        ),
      );

  /// The first lines of the stack — the exported file always carries the
  /// full stack (#144).
  static String? stackPreview(TraceEntry entry) {
    final stack = entry.stack;
    if (stack == null) return null;
    final lines = stack.trimRight().split('\n');
    final head = lines.take(3).join('\n');
    return lines.length > 3 ? '$head\n…' : head;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final mono = theme.textTheme.bodySmall
        ?.copyWith(fontFamily: 'monospace', fontFamilyFallback: ['Courier']);
    final stack = stackPreview(entry);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReadOnlyChip(
          label: entry.area,
          look: ChipThemeData(labelStyle: theme.textTheme.labelSmall),
          compact: true,
        ),
        if (entry.error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          SelectableText(entry.error!, style: mono),
        ],
        if (stack != null) ...[
          const SizedBox(height: AppSpacing.sm),
          SelectableText(stack, style: mono),
        ],
      ],
    );
  }
}

/// When an entry was written, to the second, on this device's clock.
String _traceTime(DateTime ts) =>
    DateFormat('yyyy-MM-dd HH:mm:ss').format(ts.toLocal());

/// A level's icon in its colour.
class _LevelIcon extends StatelessWidget {
  const _LevelIcon({required this.level});

  final TraceLevel level;

  static const _icons = {
    TraceLevel.debug: Icons.bug_report_outlined,
    TraceLevel.info: Icons.info_outline,
    TraceLevel.warn: Icons.warning_amber_outlined,
    TraceLevel.error: Icons.error_outline,
  };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Icon(
      _icons[level],
      color: switch (level) {
        TraceLevel.error => scheme.error,
        TraceLevel.warn => scheme.tertiary,
        TraceLevel.info => scheme.primary,
        TraceLevel.debug => scheme.outline,
      },
    );
  }
}

/// A trace entry on a phone: its level, its message, its area and time; a tap
/// opens its error and stack as at the desk.
class _TraceTile extends StatelessWidget {
  const _TraceTile({required this.entry});

  final TraceEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: _LevelIcon(level: entry.level),
      title: Text(entry.message),
      subtitle: Row(
        children: [
          ReadOnlyChip(
            label: entry.area,
            look: ChipThemeData(labelStyle: theme.textTheme.labelSmall),
            compact: true,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              _traceTime(entry.ts),
              style: theme.textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}
