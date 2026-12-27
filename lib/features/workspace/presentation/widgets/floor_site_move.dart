// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A floor changes its site: from which day on, and the sites it had before.
import 'dart:convert';

import 'package:flutter/material.dart';

import '../../../../core/codes/dk_code.dart';
import '../../../../core/data/server_error.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../plan/domain/floor_sites.dart';
import '../../../plan/domain/level.dart';

/// The day the server refuses for the move of a floor, in words, or null when [error] says nothing of a day.
String? floorDayRefusal(BuildContext context, Object error) {
  final details = serverErrorDetails(error);
  if (serverErrorCode(error) != DkCode.dkg11 || details == null) return null;
  try {
    return switch (jsonDecode(details)) {
      {'field': 'day', 'reason': 'ahead'} => context.l10n.floorSiteDayAhead,
      {'field': 'day', 'reason': 'closed', 'open_from': final String open} =>
        context.l10n.floorSiteDayClosed(appFormatOf(context).calendarDay(DateTime.parse(open))),
      _ => null,
    };
  } on FormatException catch (e, st) {
    TraceLogger.instance.log(TraceLevel.debug, 'workspace', 'a refusal without a detail to read', error: e, stackTrace: st);
    return null;
  }
}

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
          TraceLogger.instance.log(TraceLevel.error, 'workspace', 'level site change failed', error: e, stackTrace: st);
          if (!context.mounted) return l10n.workspaceGenericError;
          return floorDayRefusal(context, e) ?? wordsOf(context, e) ?? l10n.workspaceGenericError;
        }
      },
      builder: (context, refresh) => [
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
      ],
    ),
  );
  return moved;
}

/// The sites a floor had before, each with its days, the newest first; nothing for a floor that never moved.
class FloorEarlierSites extends StatelessWidget {
  const FloorEarlierSites({super.key, required this.levelId, required this.days});

  final String levelId;
  final FloorSites days;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n, format = appFormatOf(context);
    final earlier = days.earlier(levelId);
    if (earlier.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        key: ValueKey('floor-earlier-$levelId'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.floorSiteEarlier, style: Theme.of(context).textTheme.labelMedium),
          for (final span in earlier) ...[
            Text(
              span.from == null
                  ? l10n.floorSiteUntil(span.name, format.calendarDay(span.to!))
                  : l10n.floorSiteBetween(span.name, format.calendarDay(span.from!), format.calendarDay(span.to!)),
            ),
            // a first site that was taken over is what is known, not what was
            if (span.takenOver case final known?)
              Text(l10n.floorSiteKnownFrom(format.calendarDay(known)), style: Theme.of(context).textTheme.bodySmall),
          ],
        ],
      ),
    );
  }
}
