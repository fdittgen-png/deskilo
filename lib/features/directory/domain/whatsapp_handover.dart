// SPDX-License-Identifier: AGPL-3.0-or-later

import 'messenger_kinds.dart';

/// What the server says about going on in WhatsApp from a conversation. A number that is missing, hidden or of somebody who
/// blocked is one answer, [theirsMissing].
enum WhatsappState {
  ready('ready'),
  mineMissing('mine_missing'),
  theirsMissing('theirs_missing'),

  /// The business has switched WhatsApp off.
  off('off'),

  /// Not a conversation of two people, or an answer of a newer server this app does not know.
  notTwo('not_two');

  const WhatsappState(this.wire);

  /// The state as the server writes it.
  final String wire;

  /// Whether the conversation shows the way to WhatsApp at all.
  bool get offered => this != off && this != notTwo;

  /// [raw] as this app reads it; anything unknown offers nothing.
  static WhatsappState fromWire(Object? raw) => values.firstWhere((s) => s.wire == raw, orElse: () => notTwo);
}

/// The answer of the server: the state, and the number of the other one when it is [WhatsappState.ready].
class WhatsappHandover {
  const WhatsappHandover(this.state, {this.number = ''});

  /// Reads the row `whatsapp_handover_v1` answers.
  factory WhatsappHandover.fromRow(Map<String, dynamic> row) =>
      WhatsappHandover(WhatsappState.fromWire(row['state']), number: row['number'] as String? ?? '');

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
