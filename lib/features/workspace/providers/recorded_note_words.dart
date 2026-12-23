// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of a message as a page shows them while the app is being filmed. A message is stored with true names; what
// is masked here is only what is shown: the people in references, mentions and quotes. What somebody typed stays.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../domain/member_note_refs.dart';

/// The words a page shows a message in: null, the stored ones, unless the app is being filmed.
final noteWordsShownProvider = Provider<NoteWords?>((ref) => ref.watch(recordingPrivacyProvider) ? _recordingNoteWords : null);

/// The whole text of a message as a row of another feature shows it: the row hands over the stored body and needs to
/// know neither the tokens in it nor whether the app is being filmed.
final notePlainTextShownProvider = Provider<String Function(String body)>((ref) {
  final words = ref.watch(noteWordsShownProvider);
  return (body) => notePlainText(body, words: words);
});

/// The same for a list that shows only how a message begins.
final notePreviewShownProvider = Provider<String Function(String body)>((ref) {
  final words = ref.watch(noteWordsShownProvider);
  return (body) => notePreview(body, words: words);
});

/// The words of [segment] without a true name.
String _recordingNoteWords(NoteSegment segment) => switch (segment) {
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

/// Everything from the sign of a mention to the end of the line: where a name ends is not known when nobody known has it.
final RegExp _mentionToLineEnd = RegExp(r'(?<![\p{L}\d])@[^\n]*', unicode: true);

/// Where a name ends. It goes on with a letter or a digit, with a hyphen, an apostrophe or a full stop before a letter,
/// and with white space before a word with a capital, up to three small words such as "de la" standing between.
final RegExp _nameEnds = RegExp(
  r"(?![\p{L}\p{M}\d]|[-‐‑'’.]\p{L}|\s+(?:\p{Ll}[\p{Ll}\p{M}'’.-]*\s+){0,3}(?:\p{Ll}+['’-])?\p{Lu})",
  unicode: true,
);

/// [body], a message being written, with every mention that stands in it as plain text changed: a true name of [shownOf]
/// becomes the name shown for it. After any other sign the rest of the line is left out, because a true name has more than
/// one spelling; so is it for all of them while [shownOf] is null, the true names not being read. Beside it, each mention
/// shown with the one it stands for.
({String text, Map<String, String> stored}) recordedMentionsIn(String body, Map<String, String>? shownOf) {
  final stored = <String, String>{};
  // The longest name that stands there is the only one tried: the look-ahead settles it, so that a shorter name it begins
  // with never takes its place. Where even that one may go on, the whole mention is left to the mask.
  final names = [...?shownOf?.keys]..sort((a, b) => b.length.compareTo(a.length));
  final known = names.isEmpty
      ? null
      : RegExp(
          '(?<![\\p{L}\\d])@(?=(${names.map(RegExp.escape).join('|')})(?![\\p{L}\\p{M}\\d]))\\1${_nameEnds.pattern}',
          unicode: true,
        );
  // an ellipsis stands for one text only: the next text gets a longer one
  String unknown(String mention) {
    var shown = '@…';
    while (stored.containsKey(shown) && stored[shown] != mention) {
      shown = '$shown…';
    }
    stored[shown] = mention;
    return shown;
  }

  String rest(String text) =>
      text.replaceAllMapped(_mentionToLineEnd, (match) => unknown(match.group(0)!));

  String masked(String text) => known == null
      ? rest(text)
      : text.splitMapJoin(
          known,
          onMatch: (match) {
            final mention = match.group(0)!;
            final shown = '@${shownOf![mention.substring(1)]}';
            stored[shown] = mention;
            return shown;
          },
          onNonMatch: rest,
        );

  return (text: noteTextChanged(body, masked), stored: stored);
}

/// [name], or the same with a number when somebody in [taken] is already shown under it.
String freeRecordedName(String name, Set<String> taken) {
  var free = name;
  for (var n = 2; taken.contains(free); n++) {
    free = '$name ($n)';
  }
  return free;
}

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
