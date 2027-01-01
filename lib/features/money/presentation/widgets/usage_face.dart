// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #833 — the month's bookings, and what each of them costs.
//
// Three numbers per row, and they are deliberately three: the window
// BOOKED, the time actually PRESENT, and what BILLS. Booking is the
// commitment, presence is the fact, and the gap between them is the
// whole subject — a booking nobody came to bills in full, and one left
// early bills in full until somebody else agrees otherwise.
//
// The member sees their own; whoever may see the money sees everyone's.
// The list is the audit trail #833 asked for, so a corrected row keeps
// saying what it used to be.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/backend/open_requests_provider.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/ids/request_id.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/status_colors.dart';
import '../../../../core/trace/guarded.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/records_table.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../events/providers/event_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../application/usage_record_delete.dart';
import '../../domain/usage_record.dart';
import '../../providers/money_providers.dart';
import '../../providers/usage_providers.dart';
import '../../providers/usage_read_providers.dart';

/// One month of usage, newest first.
class UsageFace extends ConsumerWidget {
  const UsageFace({super.key, required this.period});

  final String period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final read = ref.watch(usageReadProvider(period));
    final async = read.whenData((r) => r.records);
    final names = ref.watch(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
    final me = ref.watch(myMemberProvider).value;

    final unprepared = read.value?.unpreparedReservations ?? 0;
    return switch (async) {
      AsyncData(value: final records) when records.isEmpty && unprepared == 0 =>
        Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Text(
            l10n.usageEmpty,
            key: const ValueKey('usage-empty'),
            style: theme.textTheme.bodyMedium
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
      AsyncData(value: final records) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (unprepared > 0)
              UsagePrepareBanner(period: period, count: unprepared),
            for (final record in records)
              UsageRecordCard(
                record: record,
                memberName: names[record.memberId] ?? '',
                // Only the person who was there may ask, which is the
                // server's rule too — the button never lies about it.
                mine: me?.id == record.memberId,
                mayRemove: (me?.isAdmin ?? false) || (me?.isOwner ?? false),
              ),
          ],
        ),
      AsyncError(:final error) => Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: ReadFailureBanner(
            error: error,
            onRetry: () => ref.invalidate(usageReadProvider(period)),
          ),
        ),
      _ => const Padding(
          padding: EdgeInsets.all(AppSpacing.md),
          child: LoadingView(),
        ),
    };
  }
}

/// One booking: what it was, what happened, what it costs.
class UsageRecordCard extends ConsumerWidget {
  const UsageRecordCard({
    super.key,
    required this.record,
    required this.memberName,
    required this.mine,
    required this.mayRemove,
  });

  final UsageRecord record;
  final String memberName;
  final bool mine;
  final bool mayRemove;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final day = appFormatOf(context).dates(DateShape.weekdayMonthDay).format(record.reservedFrom);
    final from = appFormatOf(context).time(record.reservedFrom); // #1150
    final to = appFormatOf(context).time(record.reservedTo); // #1150

    return Card(
      key: ValueKey('usage-${record.id}'),
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    [
                      day,
                      '$from–$to',
                      if (record.spaceLabel.isNotEmpty) record.spaceLabel,
                      if (!mine && memberName.isNotEmpty) memberName,
                    ].join(' · '),
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                Text(
                  usageDuration(record.countedMinutes),
                  key: ValueKey('usage-billed-${record.id}'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: record.isCorrected
                        ? AppStatusColors.successTextOf(theme.brightness)
                        : null,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              [
                l10n.usageBookedDuration(usageDuration(record.reservedMinutes)),
                if (record.actualMinutes case final actual?)
                  l10n.usagePresentDuration(usageDuration(actual)),
                l10n.usageBilledDuration(usageDuration(record.countedMinutes)),
              ].join(' · '),
              style: theme.textTheme.bodySmall
                  ?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
            // A booking nobody came to. Said plainly, because it is the
            // one line people dispute and the rule is not obvious.
            if (record.isNoShow)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  l10n.usageNoShow,
                  key: ValueKey('usage-noshow-${record.id}'),
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: theme.colorScheme.error),
                ),
              ),
            // A corrected row keeps saying what it used to be: that is
            // the audit trail, not decoration.
            if (record.isCorrected)
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  l10n.titleDashDetail(
                    l10n.usageCorrected,
                    l10n.usageWas(usageDuration(
                        record.correctedFromMinutes ?? record.reservedMinutes)),
                  ),
                  key: ValueKey('usage-corrected-${record.id}'),
                  style: theme.textTheme.bodySmall?.copyWith(
                      color: AppStatusColors.successTextOf(theme.brightness)),
                ),
              ),
            if (mine && record.leftEarly)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: ValueKey('usage-ask-${record.id}'),
                  icon: const Icon(Icons.timelapse_outlined, size: 18),
                  label: Text(
                      l10n.usageAsk),
                  onPressed: () => _ask(context, ref),
                ),
              ),
            if (mayRemove)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  key: ValueKey('usage-delete-${record.id}'),
                  style: TextButton.styleFrom(
                      foregroundColor: theme.colorScheme.error),
                  icon: const Icon(Icons.playlist_remove_outlined, size: 18),
                  label: Text(l10n.usageDelete),
                  onPressed: () => _remove(context, ref),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _ask(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final controller = TextEditingController();
    final asked = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(scrollable: true,
        title: Text(l10n.usageAsk),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.usageAskExplain(
                  usageDuration(record.reservedMinutes),
                  usageDuration(record.actualMinutes ?? 0),
                  usageDuration(record.reducibleMinutes),
                )),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              key: const ValueKey('usage-ask-reason'),
              controller: controller,
              label: l10n.usageReasonLabel,
            ),
          ],
        ),
        actions: [
          TextButton(
            key: const ValueKey('usage-face-cancel'),
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            key: const ValueKey('usage-ask-submit'),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(l10n.usageAskSubmit),
          ),
        ],
      ),
    );
    if (asked != true || !context.mounted) return;
    try {
      await ref
          .read(memberAccountCommandsProvider)
          .requestUsageCorrection(record.id, reason: controller.text.trim());
      invalidateUsage(ref);
      invalidateBookingData(ref);
      if (!context.mounted) return;
      AppSnack.success(context,
          l10n.usageAskSubmitted);
    } on Object catch (error, stack) {
      TraceLogger.instance.error('money', 'usage correction request failed',
          error: error, stackTrace: stack);
      if (!context.mounted) return;
      AppSnack.error(
          context, l10n.workspaceGenericError);
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final asked = await runGuarded(
      context,
      domain: 'money',
      message: 'usage record delete failed',
      errorText: l10n.workspaceGenericError,
      action: () => askUsageRecordDelete(
        ref.read(memberAccountCommandsProvider),
        ref.read(openRequestsProvider),
        record.id,
      ),
    );
    if (!asked) return;
    invalidateUsage(ref);
    if (context.mounted) AppSnack.success(context, l10n.usageDeleteSubmitted);
  }
}

/// #2590 — a month with bookings nobody has recorded yet reads as incomplete,
/// and recording it is the person's explicit action.
class UsagePrepareBanner extends ConsumerWidget {
  const UsagePrepareBanner({
    super.key,
    required this.period,
    required this.count,
  });

  final String period;
  final int count;

  Future<void> _prepare(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      final made = await ref
          .read(usageCommandProvider)
          .prepare(workspace.id, period, newRequestId());
      invalidateUsage(ref);
      if (!context.mounted || made == null) return;
      AppSnack.success(context, l10n.usagePrepared(made));
    } on Object catch (error, stack) {
      TraceLogger.instance.error('money', 'usage preparation failed',
          error: error, stackTrace: stack);
      if (!context.mounted) return;
      AppSnack.error(context, l10n.usagePrepareRefused);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return Card(
      key: const ValueKey('usage-prepare-banner'),
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.usagePrepareBanner(count)),
            const SizedBox(height: AppSpacing.xs),
            FilledButton.tonal(
              key: const ValueKey('usage-prepare'),
              onPressed: () => _prepare(context, ref),
              child: Text(l10n.usagePrepareAction),
            ),
          ],
        ),
      ),
    );
  }
}

/// #3627 (desk M8) — the Usage face at the desk: the month's bookings as a
/// records table — the day, the hours, the place, whose (when not mine) and
/// what of it bills. A row opens the booking's own card.
class UsageTable extends ConsumerWidget {
  const UsageTable({super.key, required this.period});

  final String period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final read = ref.watch(usageReadProvider(period));
    final names = ref.watch(memberNamesProvider).value ?? const {}; // empty-ok: names are labels; an unread one is left blank, never a figure
    final me = ref.watch(myMemberProvider).value;
    final format = appFormatOf(context);
    final day = format.dates(DateShape.weekdayMonthDay);
    String whose(UsageRecord r) =>
        me?.id == r.memberId ? '' : (names[r.memberId] ?? '');
    final unprepared = read.value?.unpreparedReservations ?? 0;
    final table = RecordsTable<UsageRecord>(
      tableId: 'usage',
      rows: read.value?.records ?? const [],
      state: switch (read) {
        AsyncError() => RecordsState.failed,
        AsyncData() => RecordsState.ready,
        _ => RecordsState.loading,
      },
      error: read.error,
      onRetry: () => ref.invalidate(usageReadProvider(period)),
      keyOf: (r) => r.id,
      searchText: (r) => '${r.spaceLabel} ${whose(r)}',
      onOpen: (r) => showTask<void>(
        context,
        size: TaskSize.short,
        builder: (_) => Padding(
          padding: AppSpacing.mdAll,
          child: UsageRecordCard(
            record: r,
            memberName: names[r.memberId] ?? '',
            mine: me?.id == r.memberId,
            mayRemove: (me?.isAdmin ?? false) || (me?.isOwner ?? false),
          ),
        ),
      ),
      cardBuilder: (context, r) => UsageRecordCard(
        record: r,
        memberName: names[r.memberId] ?? '',
        mine: me?.id == r.memberId,
        mayRemove: (me?.isAdmin ?? false) || (me?.isOwner ?? false),
      ),
      empty: Center(child: Text(l.usageEmpty)),
      initialQuery: const RecordsQuery(sortColumn: 'day', ascending: false),
      columns: [
        RecordColumn(
          id: 'day',
          label: l.calendarDay,
          kind: RecordColumnKind.date,
          flex: 3,
          hideable: false,
          sortKey: (r) => r.reservedFrom,
          cell: (_, r) => Text(day.format(r.reservedFrom)),
        ),
        RecordColumn(
          id: 'hours',
          label: l.dataReportColumnHours,
          kind: RecordColumnKind.date,
          rank: 1,
          flex: 2,
          cell: (_, r) => Text(
            '${format.time(r.reservedFrom)}–${format.time(r.reservedTo)}',
          ),
        ),
        RecordColumn(
          id: 'place',
          label: l.calendarDeskColumnPlace,
          rank: 2,
          flex: 3,
          sortKey: (r) => r.spaceLabel,
          cell: (_, r) => Text(r.spaceLabel, overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'member',
          label: l.calendarDeskColumnMember,
          rank: 0,
          flex: 3,
          sortKey: whose,
          cell: (_, r) => Text(whose(r), overflow: TextOverflow.ellipsis),
        ),
        RecordColumn(
          id: 'billed',
          label: l.usageColBilled,
          kind: RecordColumnKind.number,
          rank: 0,
          flex: 2,
          sortKey: (r) => r.countedMinutes,
          cell: (_, r) => Text(usageDuration(r.countedMinutes)),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (unprepared > 0)
          UsagePrepareBanner(period: period, count: unprepared),
        Expanded(child: table),
      ],
    );
  }
}
