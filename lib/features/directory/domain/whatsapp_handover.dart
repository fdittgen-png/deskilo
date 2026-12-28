// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../workspace/domain/member_note_refs.dart';
import 'messenger_kinds.dart';

/// The function of the server that judges what may go on in WhatsApp from a conversation.
const whatsappHandoverRpc = 'whatsapp_handover_v1';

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

/// The answer of the server: the state, the number of the other one when it is [WhatsappState.ready], and what is the
/// person's own.
class WhatsappHandover {
  const WhatsappHandover(
    this.state, {
    this.number = '',
    this.mineShared = false,
    this.mineOpen = false,
    this.asked = false,
    this.messages = const {},
  });

  /// The answer [raw] of [whatsappHandoverRpc]; what is missing in it or unknown offers nothing.
  factory WhatsappHandover.fromJson(Map<String, Object?> json) {
    final r = JsonReader(json, context: whatsappHandoverRpc);
    return WhatsappHandover(
      WhatsappState.fromWire(r.raw('state')),
      number: r.textOrAbsent('number') ?? '',
      mineShared: r.isTrue('mine_shared'),
      mineOpen: r.isTrue('mine_open'),
      asked: r.isTrue('asked'),
      messages: {
        for (final MapEntry(:key, :value) in r.objectOrAbsent('messages').json.entries)
          if (value is String) key: value,
      },
    );
  }

  final WhatsappState state;
  final String number;

  /// Whether the person shares the own number with the other one alone.
  final bool mineShared;

  /// Whether the own number is open to the other one, by such a share or by "Who sees what".
  final bool mineOpen;

  /// Whether the other one asked for the number lately and it is not open to them yet.
  final bool asked;

  /// The stored words of the messages that were asked about and may go along now, by their id.
  final Map<String, String> messages;
}

/// Somebody the person shares the own WhatsApp number with, and [since] when.
class WhatsappShare {
  const WhatsappShare({required this.userId, required this.name, this.since});

  final String userId;
  final String name;
  final DateTime? since;

  /// One row of `my_whatsapp_shares_v1`, or null when it names nobody.
  static WhatsappShare? fromRow(Map<String, Object?> row) {
    final r = JsonReader(row, context: 'my_whatsapp_shares_v1');
    final user = r.textOrAbsent('user_id');
    if (user == null) return null;
    return WhatsappShare(
        userId: user, name: r.textOrAbsent('name') ?? '', since: DateTime.tryParse(r.textOrAbsent('since') ?? ''));
  }
}

/// The conversation somebody goes on from: its [kind], its [id] and the installation that holds it ('' is the own one).
typedef WhatsappPlace = ({MessageContextKind kind, String id, String source});

/// Whether [place] can be a conversation of two at all: one between two people or one of a business, and one that exists.
bool whatsappPlaceOffers(WhatsappPlace place) =>
    place.id.isNotEmpty && (place.kind == MessageContextKind.account || place.kind == MessageContextKind.space);

/// A message of the conversation, as far as WhatsApp may take it along.
typedef WhatsappMessage = ({String id, String text, bool mine, bool locked});

/// How many characters go along at most, and how many of the last messages.
abstract final class WhatsappHandoverRules {
  static const maxText = 1000;
  static const maxQuotes = 5;

  /// How long an answer of the server counts for a tap that cannot wait for another one.
  static const answerHolds = Duration(seconds: 60);

  /// How many of the newest messages the server is asked about at once: enough for the quotations and for the subject.
  static const maxAsked = 20;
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

/// [text] in at most [max] characters, cut after a whole word.
String cutAtWord(String text, int max) {
  if (text.length <= max) return text;
  final part = text.substring(0, max - 1);
  final space = part.lastIndexOf(RegExp(r'\s'));
  return '${space > 0 ? part.substring(0, space) : part}…';
}

/// What a conversation is about: the name of an order, a booking, a class or an invoice, and the message that carries it.
typedef WhatsappSubject = ({String id, String words});

/// What the conversation is about, by the newest of its messages that says so. Only words the two have before them already,
/// and never of a message its author locked.
WhatsappSubject? whatsappSubject(Iterable<WhatsappMessage> newestFirst) {
  for (final message in newestFirst.where((m) => !m.locked)) {
    if (whatsappSubjectWords(message.text) case final words when words.isNotEmpty) return (id: message.id, words: words);
  }
  return null;
}

/// The name of the first record the stored [body] carries, or ''.
String whatsappSubjectWords(String body) {
  for (final segment in parseNoteBody(body)) {
    if (segment is NoteRecordRef) return segment.label;
    if (segment is NoteReservationRef) return segment.label;
  }
  return '';
}

/// The words of a message as they go along, without the message it quotes: that one may be locked, and its lock does not
/// travel with the quotation. A quotation cut off in the middle goes as well.
String whatsappBody(String body) => notePlainText(body.replaceAll(_quotation, '')).trim();

final _quotation = RegExp(r'\[quote:[^\]\n]*(?:\]|$)', multiLine: true);
