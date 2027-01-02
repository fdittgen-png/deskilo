// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/realtime/saved_to.dart';
import '../../../../core/text/text_limits.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_date_picker.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/closure_day_refusal.dart';
import '../../application/generate_public_holidays.dart';
import '../../domain/booking_granularity.dart';
import '../../domain/booking_policies.dart';
import '../../domain/closure_day.dart';
import '../../providers/workspace_providers.dart';
import '../widgets/public_holidays_sheet.dart';

/// The availability editor's writes (#127, #446, #600, #628, #649, #2313):
/// each asks the repository for one change and invalidates the provider that
/// shows it, or tells the person it failed. Split out of the screen (#2494);
/// it holds the build [context] and [ref] it was made for.
class AvailabilityActions {
  const AvailabilityActions(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  Future<void> toggleWeekday(
    List<int> open,
    int weekday, {
    required bool selected,
  }) async {
    final l10n = context.l10n;
    if (!selected && open.length <= 1) {
      AppSnack.error(context, l10n.availabilityLastOpenDay);
      return;
    }
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final updated = {...open};
    selected ? updated.add(weekday) : updated.remove(weekday);
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setOpenWeekdays(workspace.id, updated.toList()..sort());
    } on Object catch (e, st) {
      debugPrint('set open weekdays failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set open weekdays failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    unawaited(savedTo(ref, const ['workspaces']));
  }

  Future<void> setGranularity(BookingGranularity? granularity) async {
    if (granularity == null) return;
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setBookingGranularity(workspace.id, granularity);
    } on Object catch (e, st) {
      debugPrint('set booking granularity failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set booking granularity failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    unawaited(savedTo(ref, const ['workspaces']));
  }

  Future<void> setWorkHours(WorkHours hours) async {
    final l10n = context.l10n;
    if (!hours.isValid) {
      AppSnack.error(context, l10n.availabilityWorkHoursInvalid);
      return;
    }
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setWorkHours(workspace.id, hours);
    } on Object catch (e, st) {
      debugPrint('set work hours failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set work hours failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    unawaited(savedTo(ref, const ['workspaces']));
  }

  Future<void> setPolicy(String key, {required bool enabled}) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setBookingPolicy(workspace.id, key, enabled: enabled);
    } on Object catch (e, st) {
      debugPrint('set booking policy failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set booking policy failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    ref.invalidate(bookingPoliciesProvider);
  }

  Future<void> setOutsideHoursMode(OutsideHoursMode? mode) async {
    if (mode == null) return;
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setOutsideHoursMode(workspace.id, mode);
    } on Object catch (e, st) {
      debugPrint('set outside-hours mode failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set outside-hours mode failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    ref.invalidate(bookingPoliciesProvider);
  }

  /// #628 — the workspace default for simultaneous reservations, through
  /// the same merge-preserving booking_rules write as the other policies.
  Future<void> setSimultaneous(int value) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setSimultaneousReservations(workspace.id, value);
    } on Object catch (e, st) {
      debugPrint('set simultaneous reservations failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set simultaneous reservations failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    ref.invalidate(bookingPoliciesProvider);
  }

  /// #649 — one writer for all three numeric limits; the key decides
  /// which. Same merge-preserving booking_rules write as every other
  /// policy, so the other keys survive untouched.
  Future<void> setLimit(String key, int value) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setBookingLimit(workspace.id, key, value);
    } on Object catch (e, st) {
      debugPrint('set booking limit failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'set booking limit failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    ref.invalidate(bookingPoliciesProvider);
  }

  Future<void> pickWorkTime(
    WorkHours hours,
    int currentMinutes,
    WorkHours Function(int minutes) apply,
  ) async {
    final picked = await showAppTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: currentMinutes ~/ 60,
        minute: currentMinutes % 60,
      ),
    );
    if (picked == null || !context.mounted) return;
    await setWorkHours(apply(picked.hour * 60 + picked.minute));
  }

  /// Asks for a day and a reason and closes the business on that day; a day that is closed already is said to be.
  Future<void> addClosure() async {
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    final l10n = context.l10n;

    // the day of the business, which just after its midnight is not the one of an instant written in UTC
    final now = ref.read(businessDateOfProvider)(ref.read(clockProvider).now());
    final day = await showAppDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 2, now.month, now.day),
    );
    if (day == null || !context.mounted) return;
    final reason = await showAppDialog<String>(
      context: context,
      builder: (context) => ReasonDialog(day: day),
    );
    if (reason == null) return; // cancelled

    try {
      await ref
          .read(workspaceRepositoryProvider)
          .addClosureDay(workspace.id, day, reason.trim());
    } on Object catch (e, st) {
      debugPrint('add closure day failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'add closure day failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      if (closedAlready(e)) {
        // the day may be closed since the list was read: it is read again beside the words
        AppSnack.error(
          context,
          l10n.availabilityClosureExists(appFormatOf(context).dates(DateShape.longDate).format(day)),
        );
        unawaited(savedTo(ref, const ['closure_days']));
        return;
      }
      _showGenericError(l10n);
      return;
    }
    ref.invalidate(workspaceContextProvider); // #2561 L4: the calendar is the context's
  }

  Future<void> removeClosure(ClosureDay closure) async {
    final l10n = context.l10n;
    try {
      await ref.read(workspaceRepositoryProvider).removeClosureDay(closure.id);
    } on Object catch (e, st) {
      debugPrint('remove closure day failed: $e\n$st');
      TraceLogger.instance.error(
        'workspace',
        'remove closure day failed',
        error: e,
        stackTrace: st,
      );
      if (!context.mounted) return;
      _showGenericError(l10n);
      return;
    }
    ref.invalidate(workspaceContextProvider); // #2561 L4: the calendar is the context's
  }

  /// Opens the public-holidays generator. The screen already holds the
  /// repository for its own closure-day writes; the sheet is handed the
  /// decision rather than reaching for one itself (ADR 0024).
  void showPublicHolidays() => unawaited(
    showPublicHolidaysSheet(
      context,
      PublicHolidayGeneration(ref.read(workspaceRepositoryProvider)),
    ),
  );

  void _showGenericError(AppLocalizations l10n) {
    AppSnack.error(context, l10n.workspaceGenericError);
  }
}

/// Asks for the reason of the closure day [day], which it names above the field.
class ReasonDialog extends StatefulWidget {
  const ReasonDialog({required this.day, super.key});

  final DateTime day;

  @override
  State<ReasonDialog> createState() => ReasonDialogState();
}

class ReasonDialogState extends State<ReasonDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return AlertDialog(
      scrollable: true,
      title: Text(l10n.availabilityAddClosure),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            appFormatOf(context).dates(DateShape.longDate).format(widget.day),
            key: const ValueKey('availability-closure-day'),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            controller: _reason,
            autofocus: true,
            maxLength: TextLimits.closureReason,
            label: l10n.reservationDeleteReasonLabel,
          ),
        ],
      ),
      actions: [
        TextButton(
          key: const ValueKey('availability-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.commonCancel),
        ),
        FilledButton(
          key: const ValueKey('availability-save'),
          onPressed: () => Navigator.of(context).pop(_reason.text),
          child: Text(l10n.commonSave),
        ),
      ],
    );
  }
}
