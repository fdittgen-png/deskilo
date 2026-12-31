// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words for what a configuration brings, part by part, as somebody who opens a small business reads them.
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/capitalize.dart';
import '../../../core/i18n/fact_line.dart';
import '../../../core/l10n/closure_reason_words.dart';
import '../../../core/l10n/names_joined.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/configuration_brings.dart';
import '../domain/configuration_rows.dart';
import 'widgets/availability_tiles.dart' show formatDuration;
import 'widgets/deployment_preview_task.dart' show deploymentEntityName;

/// One line of a part: what a person calls it, and beneath it what is stated about it, empty for nothing.
typedef BroughtLine = ({String name, String detail});

/// One part of what a configuration brings: [id] names its section, [title] is read above its [lines].
typedef BroughtPart = ({String id, String title, List<BroughtLine> lines});

/// What [brings] holds in words, in the order a person asks for it; a part without a line is left out.
List<BroughtPart> configurationBringsWords(AppLocalizations l10n, AppFormat format, ConfigurationBrings brings) {
  final passes = brings.rows(ConfigurationTable.passes);
  final rooms = brings.rows(ConfigurationTable.rooms);
  return [
    for (final MapEntry(key: offer, value: rows) in brings.offers.entries)
      (
        id: offer.name,
        title: _offerTitle(l10n, offer, rows.length),
        lines: [for (final row in rows) (name: row.name, detail: _offerDetail(l10n, brings, offer, row))],
      ),
    if (passes.isNotEmpty)
      (
        id: 'passes',
        title: l10n.templateHoldsPasses(passes.length),
        lines: [for (final pass in passes) (name: pass.name, detail: _passDetail(l10n, pass))],
      ),
    if (brings.leavesPrices)
      (id: 'prices', title: l10n.reportSectionPrices, lines: [(name: l10n.configurationBringsOwnPrices, detail: '')]),
    if (rooms.isNotEmpty)
      (
        id: 'rooms',
        title: l10n.exportSheetNameOffices,
        lines: [
          for (final room in rooms)
            (name: room.name, detail: room.capacity == null ? '' : l10n.configurationBringsPlaces(room.capacity!)),
        ],
      ),
    if (brings.hours case final hours?)
      (id: 'hours', title: l10n.setupStepTitleHours, lines: [(name: _hours(l10n, format, hours), detail: '')]),
    if (brings.closures.isNotEmpty || brings.holidayYears > 0)
      (
        id: 'closures',
        title: l10n.availabilityClosureDays,
        lines: [
          if (brings.holidayYears > 0) (name: l10n.configurationBringsHolidays(brings.holidayYears), detail: ''),
          for (final (:day, :name) in brings.closures)
            if (name.isEmpty) (name: format.isoDay(day), detail: '') else (name: closureReasonText(l10n, name), detail: format.isoDay(day)),
        ],
      ),
    if (brings.functions > 0)
      (
        id: 'functions',
        title: deploymentEntityName(l10n, 'features'),
        lines: [(name: l10n.configurationBringsFunctions(brings.functions), detail: '')],
      ),
  ];
}

/// The heading over [count] rows offered as [offer], with the words the card of the library counts them in.
String _offerTitle(AppLocalizations l10n, BroughtOffer offer, int count) => switch (offer) {
  BroughtOffer.classes => l10n.templateHoldsClasses(count),
  BroughtOffer.courses => l10n.templateHoldsCourses(count),
  BroughtOffer.appointments => l10n.templateHoldsAppointments(count),
  BroughtOffer.services => l10n.templateHoldsServices(count),
  BroughtOffer.articles => l10n.templateHoldsArticles(count),
};

/// How long [row] lasts, for how many people it is and where; for an article its group and its packages.
String _offerDetail(AppLocalizations l10n, ConfigurationBrings brings, BroughtOffer offer, ConfigurationRow row) {
  final places = row.usualCapacity ?? 0;
  return factLine(l10n, [
    if (row.durationMinutes case final minutes?) _duration(l10n, minutes),
    // One person comes to an appointment: that is no number of places.
    if (places > 1 || places == 1 && offer != BroughtOffer.appointments) l10n.configurationBringsPlaces(places),
    if (row.online) l10n.directoryOnline else brings.roomsOf(row).join(', '),
    brings.groupOf(row) ?? '',
    ...brings.packagesOf(row),
  ]);
}

/// [minutes] as a timetable states them, "75 min"; from two hours on in hours, "8 hours", "2 h 30 min".
String _duration(AppLocalizations l10n, int minutes) => switch (minutes) {
  < 2 * Duration.minutesPerHour => l10n.projectsMinutes('$minutes'),
  _ when minutes % Duration.minutesPerHour == 0 => formatDuration(l10n, minutes),
  _ => l10n.projectsHoursMinutes('${minutes ~/ Duration.minutesPerHour}', '${minutes % Duration.minutesPerHour}'),
};

/// How often [pass] lets a person come and how long it is valid, in the words of the page of passes.
String _passDetail(AppLocalizations l10n, ConfigurationRow pass) {
  final (sessions, quota, days) = (pass.sessions, pass.quota, pass.validityDays);
  if (sessions != null && days != null) return l10n.sessionProductTermsCounted(sessions, days);
  return factLine(l10n, [
    if (sessions != null)
      l10n.priceUnitSessions(sessions)
    else if (quota != null && pass.quotaPer == QuotaPeriod.week)
      l10n.sessionProductTermsWeekly(quota)
    else if (quota != null && pass.quotaPer == QuotaPeriod.month)
      l10n.sessionProductTermsMonthly(quota),
    if (days != null) l10n.useCatalogueValidDays(days),
  ]);
}

/// The opening days and hours on one line: "Monday to Saturday, 08:00–21:00".
String _hours(AppLocalizations l10n, AppFormat format, BroughtHours hours) {
  final names = format.dates(DateShape.weekdayLong).dateSymbols.STANDALONEWEEKDAYS;
  String time(int minutes) => format.wallTime(DateTime(2000, 1, 1, 0, minutes));
  final days = _runs(hours.days, (day) => names[day % DateTime.daysPerWeek], l10n.configurationBringsDays);
  return [
    capitalizeFirst(namesJoined(l10n, days)),
    if ((hours.start, hours.end) case (final start?, final end?)) l10n.setupHoursRange(time(start), time(end)),
  ].join(', ');
}

/// The sorted [days] by [name], three and more in a row said by the first and the last of them, [between] the two.
List<String> _runs(List<int> days, String Function(int day) name, String Function(String from, String to) between) {
  final runs = <List<int>>[];
  for (final day in days) {
    runs.isNotEmpty && runs.last.last == day - 1 ? runs.last.add(day) : runs.add([day]);
  }
  return [
    for (final run in runs)
      if (run.length > 2) between(name(run.first), name(run.last)) else ...run.map(name),
  ];
}
