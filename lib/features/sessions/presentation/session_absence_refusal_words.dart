// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/failure/problem_report.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/absence_refusal.dart';

/// A class and an absence that meet: somebody put onto a time they are away, or given a class while their absence was being
/// approved. Null when [details] name neither.
String? absenceMeetsClassWords(AppLocalizations l10n, String? details) => switch (AbsenceRefusal.of(details)) {
  AbsenceRefusal.practitionerAway => l10n.refusalAbsenceAway,
  AbsenceRefusal.classAssigned => l10n.refusalAbsenceClassAssigned,
  _ => null,
};

/// An absence asked for, reported or changed, and refused: the reason the detail names.
String absenceRefusalWords(AppLocalizations l10n, String? details) => switch (AbsenceRefusal.of(details)) {
  AbsenceRefusal.absent => l10n.refusalAbsenceUnknown,
  AbsenceRefusal.past => l10n.refusalAbsencePast,
  AbsenceRefusal.noHours => l10n.refusalAbsenceNoHours,
  AbsenceRefusal.asked => l10n.refusalAbsenceAsked,
  AbsenceRefusal.begun => l10n.refusalAbsenceBegun,
  AbsenceRefusal.notBegun => l10n.refusalAbsenceNotBegun,
  AbsenceRefusal.over => l10n.refusalAbsenceOver,
  AbsenceRefusal.earlier => l10n.refusalAbsenceEarlier,
  AbsenceRefusal.settled => l10n.refusalAbsenceSettled,
  AbsenceRefusal.kind || AbsenceRefusal.dates || AbsenceRefusal.part => l10n.refusalAbsenceShape,
  AbsenceRefusal.practitionerAway => l10n.refusalAbsenceAway,
  AbsenceRefusal.classAssigned => l10n.refusalAbsenceClassAssigned,
  AbsenceRefusal.unknown => causeUnknown(l10n, l10n.refusalAbsenceNotSaved),
};
