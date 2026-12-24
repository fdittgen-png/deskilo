// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a change of the draft is called, what becomes of who booked the class, and what is said when the server refuses.
import 'dart:convert';

import 'package:flutter/widgets.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/i18n/week_start.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/trace/feature_refusals.dart';
import '../../features/sessions/domain/class_in_hand.dart';
import '../../features/sessions/domain/class_plan.dart' show PlanFacts;
import '../../features/sessions/domain/session_change_set.dart';
import '../../features/sessions/domain/session_date_statement.dart';
import '../../features/sessions/domain/session_leaders.dart' show DateOwn;
import '../../features/sessions/domain/session_timetable.dart';
import '../../l10n/app_localizations.dart';

/// What the draft could not be changed or published for: the server's reason, with the day a clash falls on.
String planRefusalWords(AppLocalizations l10n, PublishRefusal? refusal) {
  final words = FeatureRefusals.wordsFor(l10n, refusal?.code ?? '', refusal?.details) ?? l10n.sessionSaveFailed;
  return switch (refusal?.day) {
    final day? when day.isNotEmpty => l10n.sessionTimetableRefusedOn(words, day),
    _ => words,
  };
}

class ClassWords {
  const ClassWords({required this.l10n, required this.format, required this.services, required this.entries});

  /// The words of the classes in [facts] where [context] is.
  ClassWords.at(BuildContext context, PlanFacts facts)
    : this(
        l10n: context.l10n,
        format: businessClockFormatOf(context),
        services: facts.services,
        entries: facts.entries,
      );

  final AppLocalizations l10n;
  final AppFormat format;

  /// The names of the classes by service, and the timetable by entry.
  final Map<String, String> services;
  final Map<String, TimetableEntry> entries;

  String clock(int minute) =>
      format.wallTime(DateTime(2000, 1, 1, minute ~/ Duration.minutesPerHour, minute % Duration.minutesPerHour));

  String date(DateTime day) => format.dates(DateShape.weekdayMonthDay).format(day);

  /// The name of ISO [weekday]; the headers run from the week's first day.
  String _weekday(int weekday) =>
      weekdayHeaders(format)[(weekday - weekStartOf(format) + DateTime.daysPerWeek) % DateTime.daysPerWeek].full;

  /// A class a publication tells of: its name, its day and its time, as the business's clock reads [wall].
  String told(KeptSession session, DateTime wall) =>
      '${services[session.serviceId] ?? ''} · ${date(wall)} ${clock(wall.hour * Duration.minutesPerHour + wall.minute)}';

  /// What [change] does to which class, on which day and at what time.
  String of(PlanChange change) => switch (change) {
    EntryPlanned(:final entry) => _ofClass(
      change,
      services[entry.serviceId] ?? '',
      _weekday(entry.weekday),
      clock(entry.startMinute),
    ),
    DatePlanned(:final entryId, :final recurrenceDate, :final change) => _ofDate(
      change,
      services[entries[entryId]?.serviceId] ?? '',
      date(recurrenceDate),
    ),
  };

  String _ofClass(EntryPlanned change, String service, String day, String time) => switch (change) {
    EntryPlanned(entryId: null, entry: TimetableEntryDraft(copiedFrom: _?, :final validFrom)) =>
      l10n.sessionPlannerChangeCopied(service, date(validFrom), time),
    EntryPlanned(entryId: null) => l10n.sessionPlannerChangeNew(service, day, time),
    EntryPlanned(removes: true) => l10n.classChangeEnded(service, day, time),
    EntryPlanned(:final from?) => l10n.classChangeFrom(service, day, time, date(from)),
    EntryPlanned(entry: TimetableEntryDraft(:final validUntil?)) when _onlyEnds(change) => l10n.classChangeUntil(
      service,
      day,
      time,
      date(validUntil),
    ),
    EntryPlanned() => l10n.sessionPlannerChangeEntry(service, day, time),
  };

  /// Whether [change] leaves its class as it is and only gives it a last day.
  bool _onlyEnds(EntryPlanned change) {
    final before = entries[change.entryId]?.draft.copyWith(validUntil: () => change.entry.validUntil);
    return before != null && jsonEncode(before.toPayload()) == jsonEncode(change.entry.toPayload());
  }

  String _ofDate(DateChange? change, String service, String on) => switch (change) {
    null => l10n.sessionPlannerChangeRestored(service, on),
    DateCancelled() => l10n.sessionPlannerChangeCancelled(service, on),
    DateMoved(date: final to, :final startMinute) => l10n.sessionPlannerChangeMoved(
      service,
      on,
      date(to),
      clock(startMinute),
    ),
    DateRestaffed(roomId: null, own: DateOwn(leaders: _?)) => l10n.sessionPlannerChangeLeaders(service, on),
    DateRestaffed() => l10n.sessionPlannerChangeRestaffed(service, on),
    DatePlacesSet(:final own) => l10n.sessionPlannerChangePlaces(service, on, own.capacity ?? 0),
  };

  /// What becomes of who booked the class in [hand] once it is given as [at]; empty where nobody did, and where it stays
  /// the same class for them.
  String booked(ClassInHand hand, DateStand at, {required bool weekly}) {
    final booked = hand.session.booked;
    if (weekly && at.day.weekday != hand.session.recurrenceDate!.weekday) return l10n.classBookedStay;
    return booked == 0 || !hand.moves(at, weekly: weekly) ? '' : l10n.classBookedMove(booked);
  }
}
