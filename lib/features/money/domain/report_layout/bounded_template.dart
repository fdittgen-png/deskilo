// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one way into the template engine for a design.
//
// A design is text that a person wrote or received, and it may not ask the engine for endless work: [runTemplate] counts
// what it does. One thing is read in the text before the engine starts, because the engine passes over it in silence and
// looks for the missing end again and again: a block that is not closed. The tags are found the way the engine finds them
// (text in quotes, comments and raw passages, the lines of a liquid tag).
import 'package:deskilo_document_model/layout_units.dart' show layoutExcerpt;
import 'package:deskilo_document_model/layout_xml.dart';

import 'template_work.dart';

/// How many blocks of a design may have no end of their own. The engine reads the rest of the design twice for each of them,
/// so that twenty already take it ten seconds.
const int _maxOpen = 5;

/// [source] as a function that fills it with data, once it is sure that the engine can finish.
///
/// Refused with a [LayoutException] is a source longer than [layoutMaxSourceLength], one with more than [_maxOpen] blocks
/// that are not closed, and, when it is filled, one that asks for more work than a document can need. With [strict], for
/// checking a design and never for printing one, a single block that is not closed or was never opened is refused too.
String Function(Map<String, Object?> data) boundedTemplate(String source, {bool strict = false}) {
  if (source.length > layoutMaxSourceLength) {
    throw templateRefusal('the design is larger than the reader accepts', source);
  }
  _refuseUnbalanced(_tagsOf(source), strict: strict);
  return (data) => runTemplate(source, data);
}

/// The first placeholder or condition of [source], a layout or a band, that the engine cannot fill with [data], as short
/// as a message has room for. Null when each of them can be filled by itself. The engine names line 1 for every fault, so
/// each one is tried alone.
String? brokenTagOf(String source, Map<String, Object?> data) {
  for (final tag in _placeholders.allMatches(source)) {
    try {
      boundedTemplate(tag[0]!)(data);
    } on Object {
      // trace-exempt: the failure is the answer; the engine's own error travels with the refusal.
      return layoutExcerpt(tag[0]!);
    }
  }
  return null;
}

/// Every placeholder and condition of a design; one that is not closed runs to the end of its line.
final RegExp _placeholders = RegExp(r'\{\{[\s\S]*?\}\}|\{%[\s\S]*?%\}|\{[{%][^\n]*');

/// One placeholder or tag of a design.
class _Tag {
  const _Tag(this.text, {this.name = '', this.lines = const []});

  /// The tag as it is written, for the place of a refusal.
  final String text;

  /// The word it starts with; empty for a placeholder and for a comment.
  final String name;

  /// The tags that the lines of a liquid tag stand for.
  final List<_Tag> lines;
}

final RegExp _opening = RegExp(r'\{[{%]');
final RegExp _head = RegExp(r'\{%-?\s*(#|[a-zA-Z]\w*)');
final RegExp _verbatim = RegExp(r'^\{%-?\s*(raw|comment|doc)\s*-?%\}$');

final RegExp _endOfText = RegExp(r'\{%-?\s*end(unless|tablerow)\s*-?%\}');

/// The tags of [source] in their order. What stands between raw, comment or doc and its end is text and has none.
/// [inLiquid] says that [source] is made of the lines of a liquid tag.
List<_Tag> _tagsOf(String source, {bool inLiquid = false}) {
  final tags = <_Tag>[];
  // a passage without its end is no passage for the engine; its end is looked for once and not again for each beginning
  final endless = <String>{};
  // the engine cuts these two blocks at the first text that looks like their end, also in the middle of a passage
  var cut = 0;
  var at = 0;
  while (true) {
    final open = source.indexOf(_opening, at);
    if (open < 0) return tags;
    final name = _head.matchAsPrefix(source, open)?[1] ?? '';
    // the engine ends a comment and a liquid tag at the first closing mark, whatever quotes stand before it
    final plain = name == '#' || name.startsWith('liquid');
    final end = _endOfTag(source, open, plain: plain);
    final text = source.substring(open, end);
    at = end;
    if (name == '#') continue;
    if (plain) {
      if (inLiquid) throw templateRefusal('a liquid tag inside another', text);
      tags.add(_Tag(text, name: name, lines: _tagsOf(_linesOf(text), inLiquid: true)));
      continue;
    }
    final passage = _verbatim.firstMatch(text)?[1];
    if (passage != null && !endless.contains(passage)) {
      final close = RegExp('\\{%-?\\s*end$passage\\s*-?%\\}').allMatches(source, end).firstOrNull;
      final cutBefore = cut > 0 && _endOfText.allMatches(source, end).any((m) => m.start < (close?.start ?? 0));
      if (cutBefore) {
        // the passage has lost its end, and what follows is read as tags
      } else if (close != null) {
        at = close.end;
        continue;
      }
      if (!cutBefore) endless.add(passage);
    }
    if (name == 'unless' || name == 'tablerow') cut++;
    if (cut > 0 && (name == 'endunless' || name == 'endtablerow')) cut--;
    tags.add(_Tag(text, name: name));
  }
}

/// Where the tag of [source] that opens at [open] ends. One that is not closed runs to the end. With [plain] a quote is a
/// character like any other.
int _endOfTag(String source, int open, {required bool plain}) {
  final closing = source[open + 1] == '{' ? '}}' : '%}';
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
    } else if (source.startsWith(closing, i)) {
      return i + 2;
    }
  }
  return source.length;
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

/// The tags that need an end of their own.
const Set<String> _blocks = {
  'if', 'for', 'unless', 'case', 'capture', 'comment', 'raw', 'tablerow', 'repeat', 'doc', //
};

/// Refuses more than [_maxOpen] blocks among [tags] that are not closed. The engine passes over a block without its end, and
/// over an end without its block, in silence: the block then prints always, or never. With [strict] the first is refused.
void _refuseUnbalanced(List<_Tag> tags, {required bool strict}) {
  final open = <_Tag>[];
  var crossed = 0;
  Never refuse(_Tag tag, String why) => throw templateRefusal(why, tag.text);
  for (final tag in tags) {
    if (tag.lines.isNotEmpty) _refuseUnbalanced(tag.lines, strict: strict);
    if (_blocks.contains(tag.name)) {
      open.add(tag);
    } else if (tag.name.startsWith('end') && _blocks.contains(tag.name.substring(3))) {
      final block = tag.name.substring(3);
      if (open.isNotEmpty && open.last.name == block) {
        open.removeLast();
        continue;
      }
      if (!strict) {
        // a block that ends inside another it did not begin in is open for the engine
        final last = open.lastIndexWhere((t) => t.name == block);
        if (last >= 0) {
          open.removeAt(last);
          crossed++;
        }
        continue;
      }
      if (open.any((t) => t.name == block)) refuse(open.last, 'a block is not closed');
      refuse(tag, 'a block is closed that was not opened');
    }
  }
  if (open.isNotEmpty && strict || open.length + crossed > _maxOpen) refuse(open.lastOrNull ?? tags.first, 'a block is not closed');
}
