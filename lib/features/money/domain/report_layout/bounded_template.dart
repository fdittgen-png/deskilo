// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one way into the template engine for a design.
//
// A design is text that a person wrote or received, and the engine makes the whole list of a loop over numbers at once: a
// single line can take all the memory there is. So the tags of a design are read before the engine starts, and one that
// asks for more than a document can need is refused with its place. The tags are found the way the engine finds them
// (text in quotes, comments and raw passages, the lines of a liquid tag); otherwise a loop could hide behind a quote.
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/layout_xml.dart';
import 'package:liquify/liquify.dart';

/// How often the loops over numbers of one design may run, all of them multiplied as if each stood inside the others.
const double _maxRepeats = 10000;

/// [source] as a function that fills it with data, once it is sure that the engine can finish.
///
/// Refused with a [LayoutException] is a source longer than [layoutMaxSourceLength], a loop over numbers whose ends are not
/// written as whole numbers, and loops that together pass [_maxRepeats]. With [strict], for checking a design and never for
/// printing one, a block that is not closed or was never opened is refused too.
String Function(Map<String, Object?> data) boundedTemplate(String source, {bool strict = false}) {
  if (source.length > layoutMaxSourceLength) {
    throw _refusal('the design is larger than the reader accepts', source);
  }
  final tags = _tagsOf(source);
  _refuseEndless(tags);
  if (strict) _refuseUnbalanced(tags);
  return (data) => Template.parse(source, data: data).render();
}

/// The refusal of a design because of [why], with the start of [text] as its place.
LayoutException _refusal(String why, String text) {
  final place = layoutExcerpt(text);
  return LayoutException(LayoutError.liquid, '$why: $place', place: place);
}

/// One placeholder or tag of a design.
class _Tag {
  const _Tag(this.text, {this.name = '', this.code = '', this.lines = const []});

  /// The tag as it is written, for the place of a refusal.
  final String text;

  /// The word it starts with; empty for a placeholder and for a comment.
  final String name;

  /// [text] without what stands in quotes, which the engine never runs. Empty for a comment.
  final String code;

  /// The tags that the lines of a liquid tag stand for.
  final List<_Tag> lines;
}

final RegExp _opening = RegExp(r'\{[{%]');
final RegExp _head = RegExp(r'\{%-?\s*(#|[a-zA-Z]\w*)');
final RegExp _verbatim = RegExp(r'^\{%-?\s*(raw|comment|doc)\s*-?%\}$');

/// The tags of [source] in their order. What stands between raw, comment or doc and its end is text and has none.
/// [inLiquid] says that [source] is made of the lines of a liquid tag.
List<_Tag> _tagsOf(String source, {bool inLiquid = false}) {
  final tags = <_Tag>[];
  // a passage without its end is no passage for the engine; its end is looked for once and not again for each beginning
  final endless = <String>{};
  var at = 0;
  while (true) {
    final open = source.indexOf(_opening, at);
    if (open < 0) return tags;
    final name = _head.matchAsPrefix(source, open)?[1] ?? '';
    // the engine ends a comment and a liquid tag at the first closing mark, whatever quotes stand before it
    final plain = name == '#' || name.startsWith('liquid');
    final (:end, :code) = _readTag(source, open, plain: plain);
    final text = source.substring(open, end);
    at = end;
    if (name == '#') continue;
    if (plain) {
      if (inLiquid) throw _refusal('a liquid tag inside another', text);
      tags.add(_Tag(text, name: name, lines: _tagsOf(_linesOf(text), inLiquid: true)));
      continue;
    }
    final passage = _verbatim.firstMatch(text)?[1];
    if (passage != null && !endless.contains(passage)) {
      final close = RegExp('\\{%-?\\s*end$passage\\s*-?%\\}').allMatches(source, end).firstOrNull;
      if (close != null) {
        at = close.end;
        continue;
      }
      endless.add(passage);
    }
    tags.add(_Tag(text, name: name, code: code));
  }
}

/// Where the tag of [source] that opens at [open] ends, and its text without what stands in quotes. One that is not
/// closed runs to the end. With [plain] a quote is a character like any other.
({int end, String code}) _readTag(String source, int open, {required bool plain}) {
  final closing = source[open + 1] == '{' ? '}}' : '%}';
  final code = StringBuffer(source.substring(open, open + 2));
  String? quote;
  for (var i = open + 2; i < source.length; i++) {
    final char = source[i];
    if (quote != null) {
      if (char == r'\') {
        i++;
      } else if (char == quote) {
        quote = null;
      }
    } else if (!plain && (char == '"' || char == "'")) {
      quote = char;
      code.write(' ');
    } else if (source.startsWith(closing, i)) {
      return (end: i + 2, code: '$code$closing');
    } else {
      code.write(char);
    }
  }
  return (end: source.length, code: '$code');
}

/// The lines of the liquid tag [text], each as the tag it stands for.
String _linesOf(String text) {
  final inner = text.substring(_head.matchAsPrefix(text)!.end, text.endsWith('%}') ? text.length - 2 : text.length);
  return [
    for (final line in inner.split('\n').map((l) => l.trim()))
      if (line.startsWith('{%') || line.startsWith('{{'))
        line
      else if (line.isNotEmpty && !line.startsWith('#') && !line.startsWith('{#'))
        '{% $line %}',
  ].join();
}

final RegExp _range = RegExp(r'\(\s*(-?\d+)\.\.(-?\d+)\s*\)');
final RegExp _repeat = RegExp(r'^\{%-?\s*repeat\s*(\d+)\s*(\||-?%\})');

/// Refuses the first of [tags] with which the loops over numbers pass [_maxRepeats], or that does not say how often it
/// runs. A loop over the lines of a document is as long as the document and stays as it is.
void _refuseEndless(List<_Tag> tags) {
  var repeats = 1.0;
  void count(_Tag tag) {
    // two dots mean nothing else in the language, so whatever is left of them is a loop nobody can count
    final rest = tag.code.replaceAllMapped(_range, (m) {
      final length = double.parse(m[2]!) - double.parse(m[1]!) + 1;
      repeats *= length < 1 ? 1 : length;
      return ' ';
    });
    var known = !rest.contains('..');
    if (tag.name.startsWith('repeat')) {
      final times = _repeat.firstMatch(tag.code)?[1];
      known = known && times != null;
      if (times != null && times != '0') repeats *= double.parse(times);
    }
    // not "greater than": the difference of two endless numbers is no number, and it must not pass
    if (!known || !(repeats <= _maxRepeats)) {
      throw _refusal('a loop runs too often', tag.text);
    }
    tag.lines.forEach(count);
  }

  tags.forEach(count);
}

/// The tags that need an end of their own.
const Set<String> _blocks = {
  'if', 'for', 'unless', 'case', 'capture', 'comment', 'raw', 'tablerow', 'repeat', 'doc', //
};

/// Refuses a block among [tags] that is not closed, and the end of one that was never opened. The engine passes over both
/// in silence: the block then prints always, or never.
void _refuseUnbalanced(List<_Tag> tags) {
  final open = <_Tag>[];
  Never refuse(_Tag tag, String why) => throw _refusal(why, tag.text);
  for (final tag in tags) {
    if (tag.lines.isNotEmpty) _refuseUnbalanced(tag.lines);
    if (_blocks.contains(tag.name)) {
      open.add(tag);
    } else if (tag.name.startsWith('end') && _blocks.contains(tag.name.substring(3))) {
      final block = tag.name.substring(3);
      if (open.isNotEmpty && open.last.name == block) {
        open.removeLast();
        continue;
      }
      if (open.any((t) => t.name == block)) refuse(open.last, 'a block is not closed');
      refuse(tag, 'a block is closed that was not opened');
    }
  }
  if (open.isNotEmpty) refuse(open.last, 'a block is not closed');
}
