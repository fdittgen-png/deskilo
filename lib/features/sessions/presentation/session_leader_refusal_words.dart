// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a refusal about who leads a class, or about the places of one date (DKO01, DKO02).
import '../../../l10n/app_localizations.dart';
import '../domain/session_leader_refusal.dart';

/// What the refusal the server's [details] name says to the person who plans the class; null when it is about something
/// else.
String? sessionLeaderRefusalWords(AppLocalizations l10n, String? details) => switch (SessionLeaderRefusal.of(details)) {
  final refusal? => sessionLeaderRefusalText(l10n, refusal),
  null => null,
};

/// What [refusal] says to the person who plans the class, whether the server refused or the form judged beforehand.
/// Reasons that ask the same of the person share their words.
String sessionLeaderRefusalText(AppLocalizations l10n, SessionLeaderRefusal refusal) => switch (refusal.reason) {
  SessionLeaderRefusalReason.malformed ||
  SessionLeaderRefusalReason.leadNotTeacher ||
  SessionLeaderRefusalReason.leadDiffers ||
  SessionLeaderRefusalReason.order => l10n.refusalSessionLeadTeacher,
  SessionLeaderRefusalReason.twice => l10n.refusalSessionLeaderTwice,
  SessionLeaderRefusalReason.tooMany => l10n.refusalSessionLeadersTooMany(refusal.count),
  SessionLeaderRefusalReason.notActive => l10n.refusalSessionLeaderNotActive,
  SessionLeaderRefusalReason.service => l10n.refusalSessionLeaderService,
  SessionLeaderRefusalReason.activity => l10n.refusalSessionLeaderActivity,
  SessionLeaderRefusalReason.notTeaching => l10n.refusalSessionLeaderUnknown,
  SessionLeaderRefusalReason.appointment => l10n.refusalSessionLeaderAppointment,
  SessionLeaderRefusalReason.frozen => l10n.refusalSessionLeadersFrozen,
  SessionLeaderRefusalReason.taken => l10n.refusalSessionLeaderTaken,
  SessionLeaderRefusalReason.placesBooked => l10n.refusalSessionPlacesBooked(refusal.count),
};
