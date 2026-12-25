// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the app asks the registry of the kinds of activity (session_variants.g.dart, written from the migration that holds the
// rows): by code, and never a row that is switched off. Which words the app has for the keys of the registry is the enum
// below; the words are the app's texts (presentation/kind_words.dart). This file is pure.
import 'session_variants.g.dart';

/// A word a kind of activity can use for the person who gives a session, for a session or for a client.
enum SessionWord {
  teacher('teacher'),
  tutor('tutor'),
  trainer('trainer'),
  instructor('instructor'),
  therapist('therapist'),
  physiotherapist('physiotherapist'),
  osteopath('osteopath'),
  coach('coach'),
  nutritionist('nutritionist'),
  speechTherapist('speech_therapist'),
  stylist('stylist'),
  beautician('beautician'),
  nailTechnician('nail_technician'),
  barber('barber'),
  appointment('appointment'),
  lesson('lesson'),
  workshop('workshop'),
  client('client'),
  student('student'),
  patient('patient');

  const SessionWord(this.key);

  /// The key of the word in public.session_variants.
  final String key;

  /// The word [key] names; null for none and for a key this app has no word for, which leaves the word of the product.
  static SessionWord? fromKey(String? key) {
    for (final word in values) {
      if (word.key == key) return word;
    }
    return null;
  }
}

/// The kind of activity [code] names; null for none, for a code this app does not know and for one that is switched off, so
/// that whoever asks keeps the word and the offer of the product. [variants] is the registry, another one only in a test.
SessionVariant? sessionVariantOf(String? code, {Map<String, SessionVariant> variants = sessionVariants}) {
  final variant = variants[code];
  return variant != null && variant.active ? variant : null;
}
