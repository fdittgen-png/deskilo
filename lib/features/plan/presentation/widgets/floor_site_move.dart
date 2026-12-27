// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form that asks from which day on a floor belongs to another site.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../application/floor_site_commands.dart';
import '../../domain/floor_sites.dart';
import '../../domain/level.dart';

/// The words for a day the server refuses, or null when [error] says nothing of a day.
String? _dayRefusal(BuildContext context, Object error) => switch (floorDayRefusal(error)) {
  null => null,
  (openFrom: final DateTime open) => context.l10n.floorSiteDayClosed(appFormatOf(context).calendarDay(open)),
  _ => context.l10n.floorSiteDayAhead,
};

/// Asks from which day on [level] belongs to [siteName] and moves it with [move]. The form stays open with the words of
/// [wordsOf] when the move is refused. Answers whether the floor moved.
Future<bool> showFloorSiteMove(
  BuildContext context, {
  required Level level,
  required String siteName,
  required FloorSites days,
  required String? Function(BuildContext context, Object error) wordsOf,
  required Future<void> Function(DateTime from) move,
}) async {
  final l10n = context.l10n;
  DateTime? from = days.today;
  var moved = false;
  BuildContext? shown;
  await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.floorSiteMoveTitle(level.name, siteName),
      submitLabel: l10n.commonSave,
      submitKey: const ValueKey('floor-site-save'),
      validate: () => {if (from == null) 'from': l10n.floorSiteDayMissing},
      onSubmit: () async {
        try {
          await move(from!);
          moved = true;
          return null;
        } on Object catch (e, st) {
          final sheet = shown;
          TraceLogger.instance.log(TraceLevel.error, 'workspace', 'level site change failed', error: e, stackTrace: st);
          if (sheet == null || !sheet.mounted) return l10n.floorSiteMoveFailed;
          return _dayRefusal(sheet, e) ?? wordsOf(sheet, e) ?? l10n.floorSiteMoveFailed;
        }
      },
      builder: (context, refresh) {
        shown = context;
        return [
        AppDateField(
          key: const ValueKey('floor-site-from'),
          fieldKey: 'from',
          label: l10n.floorSiteFrom,
          value: from,
          first: days.openFrom,
          last: days.today,
          isRequired: true,
          onChanged: (read) {
            from = read.problem == null ? read.date : null;
            refresh();
          },
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(l10n.floorSiteFromHelp, style: Theme.of(context).textTheme.bodySmall),
        ];
      },
    ),
  );
  return moved;
}
