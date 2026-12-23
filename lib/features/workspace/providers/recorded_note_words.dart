// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a message as a page shows them while the app is being filmed. A message is stored with true names; what
// is masked here is only what is shown: the people in references, mentions and quotes. What somebody typed stays.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../domain/member_note_refs.dart';

/// The words a page shows a message in: null, the stored ones, unless the app is being filmed.
final noteWordsShownProvider = Provider<NoteWords?>((ref) => ref.watch(recordingPrivacyProvider) ? recordingNoteWords : null);

/// The words of [segment] without a true name.
String recordingNoteWords(NoteSegment segment) => switch (segment) {
  NoteText(:final text) => text.replaceAll(_plainMention, '@…'),
  NoteReservationRef(:final label) => _withoutPerson(label, at: 0),
  NoteSpaceRef(:final label) => label,
  // a payment's label is its month and amount: it names nobody
  NoteRecordRef(kind: NoteRecordKind.payment, :final label) => label,
  NoteRecordRef(:final label) => _withoutPerson(label, at: 1),
  // a quote is kept as plain text, where a name cannot be told from other words
  NoteQuoteRef() => '…',
  NoteMention(:final id, :final name) => recordingName(id, name),
};

/// A mention written as plain text: the sign and up to four words, the later ones with a capital. An address has a letter
/// before the sign and is left alone.
final RegExp _plainMention = RegExp(r"(?<![\p{L}\d])@\p{L}[\p{L}'’.-]*(?: \p{Lu}[\p{L}'’.-]*){0,3}", unicode: true);

/// A month as an invoice's label ends with it.
final RegExp _month = RegExp(r'^\d{4}-\d{2}$');

/// The [label] of a reference without the person it names, who stands [at] the start or second. The number, the place and
/// the day still tell what it is.
String _withoutPerson(String label, {required int at}) {
  final parts = label.split(' · ');
  // two parts name somebody only when a number stands first, as an invoice's does, and no month follows it
  final nobody = at == 1 && parts.length == 2 && (!RegExp(r'\d').hasMatch(parts.first) || _month.hasMatch(parts.last));
  if (parts.length < 2 || nobody) return label;
  return (parts..removeAt(at)).join(' · ');
}
