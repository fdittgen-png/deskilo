// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5119 — what the import sheet says beside the days: the coverage it
// cannot vouch for, the last import of the same year and region, the days
// the source no longer lists and the dates it named twice. Nothing here is
// a choice: a dropped day stays in the calendar until the owner removes it
// by hand, and a missing region is unknown, never an empty calendar.
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/closure_reason_words.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/closure_day.dart';
import '../../domain/holiday_import.dart';
import '../../domain/holiday_regions.dart';
import '../../domain/public_holidays.dart';

/// The words for where [v] stands; null for a new day.
String? holidayOriginLabel(HolidayVerdict v, AppLocalizations l10n) =>
    switch (v.origin) {
      HolidayOrigin.fresh || HolidayOrigin.unknown => null,
      HolidayOrigin.local => l10n.holidayImportOriginLocal,
      HolidayOrigin.same => l10n.holidayImportOriginSame,
      HolidayOrigin.changed => l10n.holidayImportOriginChanged(
        closureReasonText(l10n, v.previous ?? ''),
      ),
      HolidayOrigin.other => l10n.holidayImportOriginOther,
    };

/// Where an imported closure day came from; null for a day of the
/// workspace's own.
String? closureDayProvenance(BuildContext context, ClosureDay c) {
  final source = c.source;
  if (source == null) return null;
  final l10n = context.l10n;
  final region = c.sourceRegion;
  final refreshed = c.refreshedAt;
  return l10n.closureDayImportedFrom(
    source,
    '${c.sourceYear ?? ''}',
    region == null ? l10n.holidayImportNationwide : holidayRegionName(region),
    refreshed == null
        ? ''
        : appFormatOf(context)
              .dates(DateShape.longDate)
              .format(appFormatOf(context).wall(refreshed)),
  );
}

class HolidayImportReview extends StatelessWidget {
  const HolidayImportReview({
    super.key,
    required this.coverage,
    required this.verdict,
  });

  final HolidayRegionCoverage coverage;
  final HolidayReimport? verdict;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final date = appFormatOf(context).dates(DateShape.longDate);
    final v = verdict;
    final last = v?.lastRefreshedAt;
    String line(HolidayNamedDay d) => '${date.format(d.day)} · ${closureReasonText(context.l10n, d.key)}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (coverage == HolidayRegionCoverage.unknown)
          _Notice(
            key: const ValueKey('holiday-import-coverage-unknown'),
            text: l10n.holidayImportCoverageUnknown,
            color: theme.colorScheme.error,
          ),
        if (last != null)
          _Notice(
            key: const ValueKey('holiday-import-last-refresh'),
            text: l10n.holidayImportLastRefresh(
              date.format(appFormatOf(context).wall(last)),
            ),
          ),
        if (v != null && v.lockedMonths.isNotEmpty)
          _Notice(
            text: l10n.publicHolidaysLockedMonths(v.lockedMonths.join(', ')),
            color: theme.colorScheme.error,
          ),
        if (v != null && v.removed.isNotEmpty)
          _Notice(
            key: const ValueKey('holiday-import-removed'),
            text: [
              l10n.holidayImportRemovedTitle,
              for (final d in v.removed) line(d),
            ].join('\n'),
            color: theme.colorScheme.error,
          ),
        if (v != null && v.duplicates.isNotEmpty)
          _Notice(
            key: const ValueKey('holiday-import-duplicates'),
            text: [
              l10n.holidayImportDuplicatesTitle,
              for (final d in v.duplicates) line(d),
            ].join('\n'),
          ),
      ],
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.sm),
    child: Text(text, style: TextStyle(color: color)),
  );
}
