// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What stands behind a step of the setup guide, in words: the country and its money, the open days and hours, and
// through [setupStepValueReadsProvider] the prices, the VAT and the approvals.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/country_names.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../l10n/app_localizations.dart';
import '../../../l10n/dictionary_labels.dart';
import '../domain/setup_status.dart';
import '../domain/setup_step_id.dart';
import '../domain/workspace.dart';
import '../providers/business_kind_providers.dart';
import '../providers/setup_step_value_reads.dart';
import '../providers/workspace_providers.dart';

/// The value of [step] in words, watched by the row that shows it; null for a step without one, while it is read and
/// when it cannot be read. A step whose value is still missing asks for nothing.
String? setupStepValueOf(BuildContext context, WidgetRef ref, SetupStepStatus step) {
  if (!step.settled && step.value != SetupStepValue.usual) return null;
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (workspace == null) return null;
  return switch (SetupStepId.fromWire(step.step)) {
    SetupStepId.basics => _basicsValue(context.l10n, workspace),
    SetupStepId.hours => _hoursValue(context, ref),
    final id => ref.watch(setupStepValueReadsProvider)[id]?.call(context, ref, (
      currencyCode: workspace.currencyCode,
      vatRegime: workspace.vatRegime,
    )),
  };
}

/// The country, the currency and the time zone of [workspace], for example "France, EUR, Paris time".
String _basicsValue(AppLocalizations l10n, Workspace workspace) => l10n.setupValueBasics(
  localizedCountryName(l10n, workspace.countryCode),
  workspace.currencyCode,
  l10n.setupZoneCity(workspace.timezone.split('/').last.replaceAll('_', ' ')),
);

/// The open days, and with bookable places the working day; null until both are read.
String? _hoursValue(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  final format = appFormatOf(context);
  final days = switch (ref.watch(openWeekdaysProvider)) {
    AsyncData(:final value) => setupOpenDaysText(l10n, format, value),
    _ => null,
  };
  // without places the step asks for the days alone, so no hours are claimed
  if (days == null || !ref.watch(businessShapeProvider).places) return days;
  return switch (ref.watch(workHoursProvider)) {
    AsyncData(:final value) => l10n.setupValueHours(
      days,
      format.wallTime(DateTime(2026, 6, 1, 0, value.startMinutes)),
      format.wallTime(DateTime(2026, 6, 1, 0, value.endMinutes)),
    ),
    _ => null,
  };
}

/// The open days ([weekdays] in ISO 1 to 7) in words: three or more in a row by the first and the last, the others by
/// name; null when there is none.
@visibleForTesting
String? setupOpenDaysText(AppLocalizations l10n, AppFormat format, Iterable<int> weekdays) {
  final open = {...weekdays}.toList()..sort();
  if (open.isEmpty) return null;
  if (open.length == DateTime.daysPerWeek) return l10n.setupValueEveryDay;
  final names = format.dates(DateShape.weekdayLong);
  // 1 June 2026 is a Monday, so the day of that month is the ISO weekday
  String name(int day) => names.format(DateTime(2026, 6, day));
  final parts = <String>[];
  for (var first = 0; first < open.length;) {
    var last = first;
    while (last + 1 < open.length && open[last + 1] == open[last] + 1) {
      last++;
    }
    if (last - first >= 2) {
      parts.add(l10n.setupValueDays(name(open[first]), name(open[last])));
    } else {
      for (var i = first; i <= last; i++) {
        parts.add(name(open[i]));
      }
    }
    first = last + 1;
  }
  return parts.join(', ');
}
