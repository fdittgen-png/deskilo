// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/widgets.dart';

class ClassWords {
  ClassWords(BuildContext context) : language = Localizations.localeOf(context).languageCode;

  final String language;
  String _word(String en, String fr, String de, String es, String it) => switch (language) {
    'fr' => fr, 'de' => de, 'es' => es, 'it' => it, _ => en,
  };

  String get publish => _word('Publish in Me', 'Publier dans Mon espace', 'In Mein Bereich veröffentlichen',
      'Publicar en Mi espacio', 'Pubblica in Il mio spazio');
  String get off => _word('Hidden', 'Masqué', 'Verborgen', 'Oculta', 'Nascosta');
  String get members => _word('Members only', 'Adhérents uniquement', 'Nur Mitglieder', 'Solo miembros', 'Solo iscritti');
  String get registered => _word('All Deskilo accounts', 'Tous les comptes Deskilo', 'Alle Deskilo-Konten',
      'Todas las cuentas de Deskilo', 'Tutti gli account Deskilo');
  String get workspace => _word('Allow public classes for registered users', 'Autoriser les cours ouverts aux utilisateurs inscrits',
      'Öffentliche Kurse für registrierte Nutzer erlauben', 'Permitir clases públicas para usuarios registrados',
      'Consenti corsi pubblici per utenti registrati');
  String get consent => _word('Allow my classes to be offered to all Deskilo accounts',
      'Ouvrir mes cours à tous les comptes Deskilo', 'Meine Kurse für alle Deskilo-Konten freigeben',
      'Ofrecer mis clases a todas las cuentas de Deskilo', 'Offri i miei corsi a tutti gli account Deskilo');
  String get needsConsent => _word('Public access needs workspace approval and teacher opt-in in Me → Discover → Classes.',
      'Accès public soumis à l’accord de l’espace et de l’enseignant dans Mon espace → Découvrir → Cours.',
      'Öffentlich nur mit Freigabe des Betriebs und der Lehrkraft unter Mein Bereich → Entdecken → Kurse.',
      'Se requiere permiso del espacio y del docente en Mi espacio → Descubrir → Clases.',
      'Serve il consenso dello spazio e del docente in Il mio spazio → Scopri → Corsi.');
  String get empty => _word('No upcoming classes here.', 'Aucun cours à venir.', 'Keine bevorstehenden Kurse.',
      'No hay próximas clases.', 'Nessun corso in programma.');
  String get paid => _word('Requires a valid pass', 'Pass valide requis', 'Gültiger Pass erforderlich',
      'Se necesita un pase válido', 'È necessario un pass valido');
}
