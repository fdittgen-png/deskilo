// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A kind of activity speaks its own words on the sessions surface: a studio's
// practitioners are teachers, a practice gives appointments with therapists, a
// language school gives lessons to students. Which words a kind uses is a row
// of the registry (domain/session_variants.g.dart), which names them by key;
// the words themselves stand here, in the languages of the app. These are the
// kind's defaults; the business's own word for a key (the wording editor) wins
// over them, and a kind that says nothing leaves the product's word.
// Answered here are the allow-listed keys of the sessions surface, and whole
// sentences about the people of the business, which a kind says in its word for
// them (a practice's and a salon's are clients, not members). A sentence is no
// word of the wording editor, so its key is not on the allow-list.
import '../../../l10n/app_localizations.dart';
import '../domain/known_business_kind.dart';
import '../domain/session_variant.dart';
import '../domain/session_variants.g.dart';

/// A word for one and for several.
typedef WordPair = ({String one, String many});

/// The words of the kind of business or of activity [code], for
/// [Lexicon.installKindWords]; null when it brings none, is not known or is
/// switched off.
String? Function(AppLocalizations l10n, String key)? kindWordsOf(
  String? code,
) => switch (sessionVariantOf(code)) {
  final variant? => (l10n, key) => _variantWord(variant, l10n, key),
  null => null,
};

/// The word [kind] gives [key] in [l10n], or null where it keeps the product's.
String? kindWord(KnownBusinessKind kind, AppLocalizations l10n, String key) =>
    kindWordsOf(kind.code)?.call(l10n, key);

/// The word [variant] gives [key] in [l10n]: the key decides which of its three
/// words is meant and whether it is about one or several. Null where the
/// variant or the key has none.
String? _variantWord(
  SessionVariant variant,
  AppLocalizations l10n,
  String key,
) => switch (key) {
  'sessionPractitionersTitle' => wordPairOf(variant.personWord, l10n)?.many,
  'sessionTimetablePractitioner' => wordPairOf(variant.personWord, l10n)?.one,
  'sessionBookingTitle' => wordPairOf(variant.sessionWord, l10n)?.many,
  'sessionTimetableService' => wordPairOf(variant.sessionWord, l10n)?.one,
  'sessionRosterParticipants' => wordPairOf(variant.clientWord, l10n)?.many,
  'sessionPlannerBookedNotNotified' => notNotifiedSentenceOf(
    variant.clientWord,
    l10n,
  ),
  _ => null,
};

/// The words in [l10n] for the key [word] of the registry; null for none and
/// for a key this app has no words for.
WordPair? wordPairOf(String? word, AppLocalizations l10n) => switch (word) {
  'teacher' => (one: l10n.lexiconWordTeacher, many: l10n.lexiconWordTeachers),
  'tutor' => (one: l10n.lexiconWordTutor, many: l10n.lexiconWordTutors),
  'trainer' => (one: l10n.lexiconWordTrainer, many: l10n.lexiconWordTrainers),
  'instructor' => (one: l10n.lexiconWordInstructor, many: l10n.lexiconWordInstructors),
  'therapist' => (one: l10n.lexiconWordTherapist, many: l10n.lexiconWordTherapists),
  'physiotherapist' => (one: l10n.lexiconWordPhysiotherapist, many: l10n.lexiconWordPhysiotherapists),
  'osteopath' => (one: l10n.lexiconWordOsteopath, many: l10n.lexiconWordOsteopaths),
  'coach' => (one: l10n.lexiconWordCoach, many: l10n.lexiconWordCoaches),
  'nutritionist' => (one: l10n.lexiconWordNutritionist, many: l10n.lexiconWordNutritionists),
  'speech_therapist' => (one: l10n.lexiconWordSpeechTherapist, many: l10n.lexiconWordSpeechTherapists),
  'stylist' => (one: l10n.lexiconWordStylist, many: l10n.lexiconWordStylists),
  'beautician' => (one: l10n.lexiconWordBeautician, many: l10n.lexiconWordBeauticians),
  'nail_technician' => (one: l10n.lexiconWordNailTechnician, many: l10n.lexiconWordNailTechnicians),
  'barber' => (one: l10n.lexiconWordBarber, many: l10n.lexiconWordBarbers),
  'appointment' => (one: l10n.lexiconWordAppointment, many: l10n.lexiconWordAppointments),
  'lesson' => (one: l10n.lexiconWordLesson, many: l10n.lexiconWordLessons),
  'workshop' => (one: l10n.lexiconWordWorkshop, many: l10n.lexiconWordWorkshops),
  'client' => (one: l10n.lexiconWordClient, many: l10n.lexiconWordClients),
  'student' => (one: l10n.lexiconWordStudent, many: l10n.lexiconWordStudents),
  'patient' => (one: l10n.lexiconWordPatient, many: l10n.lexiconWordPatients),
  _ => null,
};

/// The sentence that nobody was told, about the people the key [clientWord]
/// names; null where the product's sentence stays. It is a sentence per word,
/// because an article and a verb follow the word in most languages.
String? notNotifiedSentenceOf(String? clientWord, AppLocalizations l10n) =>
    switch (clientWord) {
      'client' => l10n.sessionPlannerBookedNotNotifiedClients,
      'student' => l10n.sessionPlannerBookedNotNotifiedStudents,
      'patient' => l10n.sessionPlannerBookedNotNotifiedPatients,
      _ => null,
    };
