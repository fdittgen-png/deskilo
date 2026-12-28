// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'whatsapp_handover.dart';

/// The text for WhatsApp while a person writes in it. The app writes three things of it: what it is [about], the quoted
/// messages and the [link] back. Every other word is the person's, and no choice of the sheet overwrites one of those.
class WhatsappDraft {
  WhatsappDraft({required String about, String subject = '', this.link = ''})
      : _plain = _first(about),
        about = _first([about, subject].where((s) => s.isNotEmpty).join(_between));

  /// The first line: from which conversation the text comes, and what that is about.
  String about;

  /// The first line without what the conversation is about.
  final String _plain;
  final String link;

  /// The quotations as the app wrote them last, by the message they are of.
  Map<String, String> _quotes = const {};

  /// The messages whose quotation the person changed or took out: the app does not write them again.
  final _theirs = <String>{};

  /// The text as it was when the context was taken out, and what was left of it then.
  ({String whole, String rest})? _put;

  /// The text before the person writes anything: the context with [quoted], the words of each message by its id, the oldest
  /// first.
  String start(Map<String, String> quoted) {
    _quotes = _lines(quoted, _room(_joined([about, link])));
    return _joined([about, ..._quotes.values, link]);
  }

  /// [text] with exactly the messages [quoted] quoted, where the quotation stood. A quotation the person changed stays as it
  /// is. The quotation takes the room that is left, so the link back is never what gets cut.
  String requote(String text, Map<String, String> quoted) {
    final lines = text.split('\n');
    _theirs.addAll([
      for (final MapEntry(key: id, value: line) in _quotes.entries)
        if (!lines.contains(line)) id,
    ]);
    final at = lines.indexWhere(_quotes.values.contains);
    for (final line in _quotes.values) {
      lines.remove(line);
    }
    _quotes = _lines({
      for (final MapEntry(key: id, value: words) in quoted.entries)
        if (!_theirs.contains(id)) id: words,
    }, _room(lines.join('\n')));
    final head = lines.indexOf(about);
    final foot = link.isEmpty ? -1 : lines.lastIndexWhere((line) => line.contains(link));
    final place = switch (at) {
      >= 0 => at,
      _ when head >= 0 => head + 1,
      _ when foot >= 0 => foot,
      _ => lines.length,
    };
    lines.insertAll(math.min(place, lines.length), _quotes.values);
    return lines.join('\n').trim();
  }

  /// [text] without what the conversation is about, also where the person moved it or wrote around it. A quotation keeps its
  /// own words: the server is asked about each of those by itself.
  String withoutSubject(String text) {
    final said = about.startsWith(_plain) ? about.substring(_plain.length) : '';
    about = _plain;
    if (said.isEmpty) return text;
    final lines = text.split('\n');
    final whole = lines.any((line) => !line.startsWith(_mark) && line.contains(said));
    final words = whole ? said : said.replaceFirst(_between, '');
    return [for (final line in lines) if (line.startsWith(_mark)) line else line.replaceAll(words, '')].join('\n').trim();
  }

  /// [text] without the whole context: what the person wrote besides. Every quotation goes, also one the person changed;
  /// [withContext] brings all of it back.
  String withoutContext(String text) {
    final rest = [
      for (final line in text.split('\n'))
        if (line != about && !line.startsWith(_mark) && !(link.isNotEmpty && line.contains(link))) line,
    ].join('\n').trim();
    _put = (whole: text, rest: rest);
    return rest;
  }

  /// [text] with the context again: as it was before [withoutContext] when nothing was written since, else around what was.
  String withContext(String text) {
    final put = _put;
    _put = null;
    if (put == null || put.rest == text.trim()) return put?.whole ?? text;
    _quotes = _lines(_words, _room(_joined([about, text, link])));
    return _joined([about, ..._quotes.values, text.trim(), link]);
  }

  /// The words of the quotations written last, by their message.
  Map<String, String> get _words =>
      {for (final MapEntry(key: id, value: line) in _quotes.entries) id: line.substring(_mark.length)};

  /// How many characters are left for quotations beside [rest].
  static int _room(String rest) => WhatsappHandoverRules.maxText - rest.length - 1;

  /// [quoted] as quotations of one line each, in [room] characters together. The newest one takes its share first, and what
  /// a short one leaves goes to the others.
  static Map<String, String> _lines(Map<String, String> quoted, int room) {
    final cut = <MapEntry<String, String>>[];
    var left = room;
    var open = quoted.length;
    for (final MapEntry(key: id, value: words) in quoted.entries.toList().reversed) {
      final share = left ~/ open-- - 1 - _mark.length;
      if (share < _least) continue;
      final line = '$_mark${cutAtWord(_oneLine(words), share)}';
      cut.add(MapEntry(id, line));
      left -= line.length + 1;
    }
    return Map.fromEntries(cut.reversed);
  }

  /// [about] as the first line, which leaves room for the rest.
  static String _first(String about) => cutAtWord(_oneLine(about), WhatsappHandoverRules.maxText ~/ 4);

  static String _oneLine(String text) => text.replaceAll(RegExp(r'\s*\n\s*'), ' ').trim();

  static String _joined(List<String> lines) => lines.where((line) => line.trim().isNotEmpty).join('\n');

  /// What stands between the conversation and what it is about.
  static const _between = ' · ';

  /// How WhatsApp writes a quotation.
  static const _mark = '> ';

  /// A quotation of fewer characters says nothing.
  static const _least = 12;
}
