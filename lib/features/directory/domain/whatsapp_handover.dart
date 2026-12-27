// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../workspace/domain/member_note_refs.dart';
import 'messenger_kinds.dart';

/// What the server says about going on in WhatsApp from a conversation. A number that is missing, hidden or of somebody who
/// blocked is one answer, [theirsMissing].
enum WhatsappState {
  ready('ready'),
  mineMissing('mine_missing'),
  theirsMissing('theirs_missing'),

  /// The business has switched WhatsApp off.
  off('off'),

  /// Not a conversation of two people.
  notTwo('not_two'),

  /// An answer of a newer server this app does not know; it offers nothing.
  unknown('');

  const WhatsappState(this.wire);

  /// The state as the server writes it.
  final String wire;

  /// Whether the conversation shows the way to WhatsApp at all.
  bool get offered => this == ready || this == mineMissing || this == theirsMissing;

  /// [raw] as this app reads it; anything unknown offers nothing.
  static WhatsappState fromWire(Object? raw) => values.firstWhere((s) => s.wire == raw, orElse: () => unknown);
}

/// The answer of the server: the state, and the number of the other one when it is [WhatsappState.ready].
class WhatsappHandover {
  const WhatsappHandover(this.state, {this.number = ''});

  final WhatsappState state;
  final String number;
}

/// The conversation somebody goes on from: its [kind], its [id] and the installation that holds it ('' is the own one).
typedef WhatsappPlace = ({MessageContextKind kind, String id, String source});

/// A message of the conversation, as far as WhatsApp may take it along.
typedef WhatsappMessage = ({String text, bool mine, bool locked});

/// How many characters go along at most, and how many of the last messages.
abstract final class WhatsappHandoverRules {
  static const maxText = 1000;
  static const maxQuotes = 5;
}

/// The last [count] messages that may go along, the oldest first, and how many locked ones were left out on the way there.
/// [newestFirst] is the order a conversation is read in.
({List<WhatsappMessage> taken, int left}) whatsappQuotes(Iterable<WhatsappMessage> newestFirst, int count) {
  final taken = <WhatsappMessage>[];
  var left = 0;
  for (final message in newestFirst) {
    if (taken.length >= count) break;
    if (message.locked) {
      left++;
    } else if (message.text.trim().isNotEmpty) {
      taken.add(message);
    }
  }
  return (taken: taken.reversed.toList(), left: left);
}

/// The text for WhatsApp: what it is about, the quoted lines, and the [link] back. Too long a text loses words before the
/// link, never the link, because without it nobody finds the way back.
String whatsappText({required String about, List<String> quoted = const [], String link = ''}) {
  final head = [about, for (final line in quoted) '> ${line.replaceAll(RegExp(r'\s*\n\s*'), ' ')}']
      .where((line) => line.trim().isNotEmpty)
      .join('\n');
  final tail = link.isEmpty ? '' : '\n$link';
  return '${cutAtWord(head, WhatsappHandoverRules.maxText - tail.length)}$tail'.trim();
}

/// [text] in at most [max] characters, cut after a whole word.
String cutAtWord(String text, int max) {
  if (text.length <= max) return text;
  final part = text.substring(0, max - 1);
  final space = part.lastIndexOf(RegExp(r'\s'));
  return '${space > 0 ? part.substring(0, space) : part}…';
}

/// What the conversation is about: the name of the newest order, booking, class or invoice its messages carry. Only words
/// the two have before them already, and never of a message its author locked.
String whatsappSubject(Iterable<WhatsappMessage> newestFirst) {
  for (final message in newestFirst.where((m) => !m.locked)) {
    for (final segment in parseNoteBody(message.text)) {
      if (segment is NoteRecordRef) return segment.label;
      if (segment is NoteReservationRef) return segment.label;
    }
  }
  return '';
}

/// The words of a message as they go along, without the message it quotes: that one may be locked, and its lock does not
/// travel with the quotation. A quotation cut off in the middle goes as well.
String whatsappBody(String body) => notePlainText(body.replaceAll(_quotation, '')).trim();

final _quotation = RegExp(r'\[quote:[^\]\n]*(?:\]|$)', multiLine: true);
