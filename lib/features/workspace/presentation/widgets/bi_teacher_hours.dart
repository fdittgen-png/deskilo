// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours given per teacher in the period of the page: the button that opens them and the list itself.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/loading_view.dart';
import '../../domain/bi_query.dart';
import '../../domain/kpi_contract.dart';
import '../../domain/teacher_hours.dart';
import '../../domain/workspace_permission.dart';
import '../../providers/teacher_hours_provider.dart';
import '../../providers/workspace_providers.dart';
import 'bi_toolbar.dart' show biPeriodLabel;

/// Opens the hours per teacher of [period]; nothing at all for whoever may not see people. The list asks for the right
/// again when it opens.
class BiTeacherHoursButton extends ConsumerWidget {
  const BiTeacherHoursButton({super.key, required this.workspaceId, required this.period});

  final String workspaceId;
  final BiPeriod period;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(myPermissionsProvider).contains(WorkspacePermission.viewPersonalData)) return const SizedBox.shrink();
    return TextButton.icon(
      key: const ValueKey('bi-teacher-hours-open'),
      icon: const Icon(Icons.schedule),
      label: Text(context.l10n.teacherHoursTitle),
      onPressed: () => showTask<void>(
        context,
        size: TaskSize.standard,
        builder: (_) => BiTeacherHours(question: (workspaceId: workspaceId, period: period)),
      ),
    );
  }
}

/// The hours of one period as they open beside the page: one line per teacher, by name.
@visibleForTesting
class BiTeacherHours extends ConsumerWidget {
  const BiTeacherHours({super.key, required this.question});

  final TeacherHoursQuestion question;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final read = teacherHoursProvider(question);
    return SingleChildScrollView(
      key: const ValueKey('bi-teacher-hours'),
      padding: AppSpacing.mdAll,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            [l10n.teacherHoursTitle, biPeriodLabel(question.period, l10n, appFormatOf(context).locale)].join(' · '),
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: AppSpacing.sm),
          ...switch (ref.watch(read)) {
            AsyncData(:final value) => _lines(context, value),
            // #4414 kept: a refusal in its own words, and no Try again where asking again changes nothing
            AsyncError(error: KpiForbidden()) => [Text(l10n.biForbidden, key: const ValueKey('teacher-hours-forbidden'))],
            AsyncError(:final error) => [
              ReadFailureBanner(
                error: error,
                retryKey: const ValueKey('teacher-hours-retry'),
                onRetry: () => ref.invalidate(read),
              ),
            ],
            _ => const [LoadingView()],
          },
        ],
      ),
    );
  }

  /// The lines of [hours], and under them what they count.
  List<Widget> _lines(BuildContext context, TeacherHours hours) {
    final l10n = context.l10n;
    if (hours.withheld) return [Text(l10n.biSessionsFewCustomers, key: const ValueKey('teacher-hours-withheld'))];
    if (hours.unreadable) return [Text(l10n.teacherHoursUnreadable, key: const ValueKey('teacher-hours-unreadable'))];
    if (hours.isEmpty) return [Text(l10n.teacherHoursNone, key: const ValueKey('teacher-hours-none'))];
    final format = appFormatOf(context);
    Widget line(String key, String name, int minutes) => ListTile(
      key: ValueKey('teacher-hours-$key'),
      contentPadding: EdgeInsets.zero,
      title: Text(name),
      // under the name rather than beside it: both stay whole in large text
      subtitle: Text(l10n.projectsHoursMinutes(format.number(minutes ~/ 60), '${minutes % 60}')),
    );
    final small = Theme.of(context).textTheme.bodySmall;
    return [
      for (final t in hours.teachers) line(t.id, t.name, t.minutes),
      if (hours.othersMinutes > 0) line('others', l10n.biSessionsOthers, hours.othersMinutes),
      if (hours.nobodyMinutes > 0) line('nobody', l10n.biSessionsNoTeacher, hours.nobodyMinutes),
      if (hours.shared) Text(l10n.teacherHoursShared, key: const ValueKey('teacher-hours-shared'), style: small),
      if (hours.othersMinutes > 0) Text(l10n.biSessionsFewCustomers, style: small),
      Text(l10n.teacherHoursCounted, style: small),
    ];
  }
}
