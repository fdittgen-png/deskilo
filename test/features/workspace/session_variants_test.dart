// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The registry of the kinds of activity as the app reads it: studio, practice and salon say in five languages exactly what
// they said before the registry, the new kinds say their own words, an unknown or switched-off code leaves the product's
// word, and no row names a word the app does not have.
import 'package:deskilo/core/l10n/lexicon.dart';
import 'package:deskilo/features/workspace/domain/session_variant.dart';
import 'package:deskilo/features/workspace/domain/session_variants.g.dart';
import 'package:deskilo/features/workspace/presentation/kind_words.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The sentence about the people of the business, which no wording editor offers.
const _sentence = 'sessionPlannerBookedNotNotified';

/// Everything a kind of activity may say: the allow-listed keys, and the sentence.
final _keys = [...lexiconAllowList.keys, _sentence];

/// What the kind of activity [code] says in the language [locale], by key; a key it leaves to the product is absent.
Map<String, String> _said(String code, String locale) {
  final l10n = lookupAppLocalizations(Locale(locale));
  return {for (final key in _keys) key: ?kindWordsOf(code)?.call(l10n, key)};
}

/// The words of one kind in one language, in the order practitioners, practitioner, sessions, session, clients, sentence;
/// null where the product's word stays.
Map<String, String> _words(String? people, String? person, String? sessions, String? session, String? clients, String? sentence) => {
  'sessionBookingTitle': ?sessions,
  'sessionTimetableService': ?session,
  'sessionPractitionersTitle': ?people,
  'sessionTimetablePractitioner': ?person,
  'sessionRosterParticipants': ?clients,
  _sentence: ?sentence,
};

void main() {
  test('studio, practice and salon read as before in five languages', () {
    const clientsSentence = {
      'en': 'Clients are not notified: notices are off.',
      'de': 'Die Kundschaft wird nicht benachrichtigt: Die Hinweise sind ausgeschaltet.',
      'fr': 'Les clients ne sont pas prévenus : les avis sont désactivés.',
      'es': 'Los clientes no reciben aviso: los avisos están desactivados.',
      'it': 'I clienti non vengono avvisati: gli avvisi sono disattivati.',
    };
    final before = {
      'en': (
        studio: _words('Teachers', 'Teacher', null, null, null, null),
        practice: _words('Therapists', 'Therapist', 'Appointments', 'Appointment', 'Clients', clientsSentence['en']),
        salon: _words('Stylists', 'Stylist', 'Appointments', 'Appointment', 'Clients', clientsSentence['en']),
      ),
      'de': (
        studio: _words('Lehrkräfte', 'Lehrkraft', null, null, null, null),
        practice: _words('Therapeuten', 'Therapeut', 'Termine', 'Termin', 'Kundschaft', clientsSentence['de']),
        salon: _words('Friseure', 'Friseur', 'Termine', 'Termin', 'Kundschaft', clientsSentence['de']),
      ),
      'fr': (
        studio: _words('Professeurs', 'Professeur', null, null, null, null),
        practice: _words('Thérapeutes', 'Thérapeute', 'Rendez-vous', 'Rendez-vous', 'Clients', clientsSentence['fr']),
        salon: _words('Coiffeurs', 'Coiffeur', 'Rendez-vous', 'Rendez-vous', 'Clients', clientsSentence['fr']),
      ),
      'es': (
        studio: _words('Profesores', 'Profesor', null, null, null, null),
        practice: _words('Terapeutas', 'Terapeuta', 'Citas', 'Cita', 'Clientes', clientsSentence['es']),
        salon: _words('Estilistas', 'Estilista', 'Citas', 'Cita', 'Clientes', clientsSentence['es']),
      ),
      'it': (
        studio: _words('Insegnanti', 'Insegnante', null, null, null, null),
        practice: _words('Terapeuti', 'Terapeuta', 'Appuntamenti', 'Appuntamento', 'Clienti', clientsSentence['it']),
        salon: _words('Stilisti', 'Stilista', 'Appuntamenti', 'Appuntamento', 'Clienti', clientsSentence['it']),
      ),
    };
    expect(before.keys.toSet(), {for (final l in AppLocalizations.supportedLocales) l.languageCode});
    for (final MapEntry(key: locale, value: words) in before.entries) {
      expect(_said('studio', locale), words.studio, reason: locale);
      expect(_said('practice', locale), words.practice, reason: locale);
      expect(_said('salon', locale), words.salon, reason: locale);
    }
  });

  test('a language school, a tutor and a physiotherapist read their own words', () {
    expect(_said('languages', 'en'), _words('Teachers', 'Teacher', 'Lessons', 'Lesson', 'Students', 'Students are not notified: notices are off.'));
    expect(_said('languages', 'de'), _words('Lehrkräfte', 'Lehrkraft', 'Unterrichtsstunden', 'Unterrichtsstunde', 'Lernende',
        'Die Lernenden werden nicht benachrichtigt: Die Hinweise sind ausgeschaltet.'));
    expect(_said('tutoring', 'en'), _words('Tutors', 'Tutor', 'Lessons', 'Lesson', 'Students', 'Students are not notified: notices are off.'));
    expect(_said('tutoring', 'es'), _words('Profesores particulares', 'Profesor particular', 'Clases', 'Clase', 'Estudiantes',
        'Los estudiantes no reciben aviso: los avisos están desactivados.'));
    expect(_said('physiotherapy', 'en'), _words('Physiotherapists', 'Physiotherapist', 'Appointments', 'Appointment', 'Patients',
        'Patients are not notified: notices are off.'));
    expect(_said('physiotherapy', 'fr'), _words('Kinésithérapeutes', 'Kinésithérapeute', 'Rendez-vous', 'Rendez-vous', 'Patients',
        'Les patients ne sont pas prévenus : les avis sont désactivés.'));
    expect(_said('physiotherapy', 'it'), _words('Fisioterapisti', 'Fisioterapista', 'Appuntamenti', 'Appuntamento', 'Pazienti',
        'I pazienti non vengono avvisati: gli avvisi sono disattivati.'));
  });

  test('an unknown code, none, and a switched-off one leave the word of the product', () {
    expect(kindWordsOf('bakery_chain'), isNull);
    expect(kindWordsOf(null), isNull);
    const off = (
      family: 'studio',
      usualOffer: 'class',
      personWord: 'teacher',
      sessionWord: 'lesson',
      clientWord: 'student',
      starterCategories: <String>[],
      active: false,
    );
    expect(sessionVariantOf('chess', variants: const {'chess': off}), isNull);
    expect(sessionVariantOf('languages'), sessionVariants['languages']);
  });

  test('a word the app does not have is no word, never an error', () {
    expect(SessionWord.fromKey('astronaut'), isNull);
    expect(SessionWord.fromKey(null), isNull);
    expect([for (final word in SessionWord.values) SessionWord.fromKey(word.key)], SessionWord.values);
  });

  test('every word of the registry is there in five languages, one and several, and the sentence names the clients', () {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final MapEntry(key: code, value: variant) in sessionVariants.entries) {
        final said = _said(code, locale.languageCode);
        // Which keys of the app each word of the row answers; the last of them holds the word for several.
        final answered = {
          variant.personWord: ['sessionTimetablePractitioner', 'sessionPractitionersTitle'],
          variant.sessionWord: ['sessionTimetableService', 'sessionBookingTitle'],
          variant.clientWord: [_sentence, 'sessionRosterParticipants'],
        };
        for (final MapEntry(key: word, value: keys) in answered.entries) {
          if (word == null) continue;
          expect(SessionWord.fromKey(word), isNotNull, reason: '$code names $word, which the app has no word for');
          for (final key in keys) {
            expect(said[key] ?? '', isNotEmpty, reason: '$locale, $code: $word says nothing for $key');
          }
        }
        if (variant.clientWord != null) {
          expect(said[_sentence]!.toLowerCase(), contains(said['sessionRosterParticipants']!.toLowerCase()), reason: '$locale, $code');
        }
      }
    }
  });
}
