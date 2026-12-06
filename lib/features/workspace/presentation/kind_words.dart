// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3641 — a business kind speaks its own words on the sessions surface: a
// studio's practitioners are teachers, a practice gives appointments with
// therapists, a salon appointments with stylists. These are the kind's
// defaults; the business's own word for a key (the wording editor, #1277)
// wins over them, and a kind that says nothing leaves the product's word.
// Only allow-listed keys of the sessions surface are answered here.
import '../../../l10n/app_localizations.dart';
import '../domain/known_business_kind.dart';

/// The words of the business kind [code], for [Lexicon.installKindWords];
/// null when the kind brings none.
String? Function(AppLocalizations l10n, String key)? kindWordsOf(
  String? code,
) => switch (KnownBusinessKind.fromCode(code)) {
  final kind? when _speaks.contains(kind) => (l10n, key) => kindWord(
    kind,
    l10n,
    key,
  ),
  _ => null,
};

const _speaks = {
  KnownBusinessKind.studio,
  KnownBusinessKind.practice,
  KnownBusinessKind.salon,
};

/// The word [kind] gives [key] in [l10n], or null where it keeps the product's.
String? kindWord(KnownBusinessKind kind, AppLocalizations l10n, String key) =>
    switch ((kind, key)) {
      (KnownBusinessKind.studio, 'sessionPractitionersTitle') =>
        l10n.lexiconWordTeachers,
      (KnownBusinessKind.studio, 'sessionTimetablePractitioner') =>
        l10n.lexiconWordTeacher,
      (
        KnownBusinessKind.practice || KnownBusinessKind.salon,
        'sessionBookingTitle',
      ) =>
        l10n.lexiconWordAppointments,
      (
        KnownBusinessKind.practice || KnownBusinessKind.salon,
        'sessionTimetableService',
      ) =>
        l10n.lexiconWordAppointment,
      (KnownBusinessKind.practice, 'sessionPractitionersTitle') =>
        l10n.lexiconWordTherapists,
      (KnownBusinessKind.practice, 'sessionTimetablePractitioner') =>
        l10n.lexiconWordTherapist,
      (KnownBusinessKind.salon, 'sessionPractitionersTitle') =>
        l10n.lexiconWordStylists,
      (KnownBusinessKind.salon, 'sessionTimetablePractitioner') =>
        l10n.lexiconWordStylist,
      (
        KnownBusinessKind.practice || KnownBusinessKind.salon,
        'sessionRosterParticipants',
      ) =>
        l10n.lexiconWordClients,
      _ => null,
    };
