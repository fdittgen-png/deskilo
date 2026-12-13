// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4834 — the bundled guide as something to search: its headings, the
// chapters they belong to and the text under each, read once per language
// from the same Markdown the help screen shows. The headings are read when
// the index is built; the text of a section is folded (accents and case,
// as everywhere search folds) only the first time a search reaches it, and
// a search yields its matches one by one, so the first few cost only the
// sections before them. Pure Dart: the help screen and the app's search
// both read it.
import '../../../core/text/collation.dart';

/// One heading of the guide and the text under it up to the next heading.
final class GuideSection {
  const GuideSection._(
    this.ordinal,
    this.level,
    this.title,
    this.chapter,
    this.occurrence,
    this.anchor,
  );

  /// Its place among every heading of the guide, from 0.
  final int ordinal;

  /// 1 for a guide's title, 2 for a chapter, 3 and more within one.
  final int level;

  /// The heading as the guide shows it, without its Markdown marks.
  final String title;

  /// The index of its chapter in [GuideIndex.chapters].
  final int chapter;

  /// How many earlier headings bear the same title (a setup chapter and a
  /// user chapter may both be "How to use this guide").
  final int occurrence;

  /// Its help anchor (`user.money.vat`), when the guide names one.
  final String? anchor;
}

/// A guide's title (level 1) or one of its chapters (level 2) with the
/// sections that follow it.
final class GuideChapter {
  const GuideChapter._(this.first, this.end);

  /// The ordinal of its own heading.
  final int first;

  /// The ordinal after its last section.
  final int end;
}

/// One place a search found: a heading, or a line of text in [section].
final class GuideMatch {
  const GuideMatch._(this.section, this.text);

  final GuideSection section;

  /// The line that matched, without its Markdown marks; null when the
  /// heading itself matched.
  final String? text;

  bool get inHeading => text == null;
}

/// The headings, chapters and text of one language's guide.
final class GuideIndex {
  GuideIndex._(this.sections, this.chapters, this._lines, this._bodies)
    : _folded = List.filled(sections.length, null);

  /// Reads [markdown] (the compiled guide); [anchors] (anchor → heading,
  /// in the guide's order) names the sections' anchors.
  factory GuideIndex.parse(
    String markdown, {
    Map<String, String> anchors = const {},
  }) {
    final waiting = <String, List<String>>{};
    for (final e in anchors.entries) {
      (waiting[guideFold(e.value)] ??= []).add(e.key);
    }
    final lines = markdown.split('\n');
    final sections = <GuideSection>[];
    final chapters = <GuideChapter>[];
    final bodies = <(int, int)>[];
    final seen = <String, int>{};
    var chapterStart = -1;
    for (var i = 0; i < lines.length; i++) {
      final heading = _heading.firstMatch(lines[i]);
      if (heading == null) continue;
      final level = heading[1]!.length;
      final title = _inline(heading[2]!.replaceFirst(RegExp(r'\s+#+\s*$'), ''));
      final folded = guideFold(title);
      final ordinal = sections.length;
      if (level <= 2 || chapterStart < 0) {
        if (chapterStart >= 0) {
          chapters.add(GuideChapter._(chapterStart, ordinal));
        }
        chapterStart = ordinal;
      }
      if (bodies.isNotEmpty) bodies.last = (bodies.last.$1, i);
      bodies.add((i + 1, lines.length));
      final anchorsLeft = waiting[folded];
      sections.add(
        GuideSection._(
          ordinal,
          level,
          title,
          chapters.length,
          seen[folded] ?? 0,
          anchorsLeft == null || anchorsLeft.isEmpty
              ? null
              : anchorsLeft.removeAt(0),
        ),
      );
      seen[folded] = (seen[folded] ?? 0) + 1;
    }
    if (chapterStart >= 0) {
      chapters.add(GuideChapter._(chapterStart, sections.length));
    }
    return GuideIndex._(sections, chapters, lines, bodies);
  }

  /// Every heading, in the guide's order.
  final List<GuideSection> sections;

  /// The guides' titles and chapters, in the guide's order.
  final List<GuideChapter> chapters;

  final List<String> _lines;

  /// The lines under each section: from, to (exclusive).
  final List<(int, int)> _bodies;

  /// Each section's searchable lines, plain and folded, once read.
  final List<List<(String, String)>?> _folded;

  /// The heading that opens [chapter].
  GuideSection headingOf(GuideChapter chapter) => sections[chapter.first];

  /// The section [anchor] names, if any.
  GuideSection? sectionFor(String anchor) {
    for (final s in sections) {
      if (s.anchor == anchor) return s;
    }
    return null;
  }

  /// The chapter [section] belongs to.
  GuideChapter chapterOf(GuideSection section) => chapters[section.chapter];

  /// Where [query] is, in the guide's order: a section's heading first,
  /// then each line of its text. Lazy: take as many as are shown.
  Iterable<GuideMatch> search(String query) sync* {
    final needle = guideFold(query);
    if (needle.isEmpty) return;
    for (final s in sections) {
      if (guideFold(s.title).contains(needle)) yield GuideMatch._(s, null);
      for (final (plain, folded) in _textOf(s.ordinal)) {
        if (folded.contains(needle)) yield GuideMatch._(s, plain);
      }
    }
  }

  List<(String, String)> _textOf(int ordinal) =>
      _folded[ordinal] ??= _read(ordinal);

  List<(String, String)> _read(int ordinal) {
    final (from, to) = _bodies[ordinal];
    return [
      for (var i = from; i < to; i++)
        if (_plainLine(_lines[i]) case final plain? when plain.isNotEmpty)
          (plain, guideFold(plain)),
    ];
  }
}

/// [text] folded as search folds it (accents and case, `foldForSearch`),
/// its white space collapsed.
String guideFold(String text) =>
    foldForSearch(text).replaceAll(RegExp(r'\s+'), ' ').trim();

final _heading = RegExp(r'^ {0,3}(#{1,6})\s+(.*)$');
final _image = RegExp(r'!\[[^\]]*\]\([^)]*\)');
final _link = RegExp(r'\[([^\]]*)\]\([^)]*\)');
final _tag = RegExp(r'<[^>]*>');
final _marks = RegExp(r'[*`]');
final _block = RegExp(r'^\s*(?:>\s*)*(?:[-+]\s+|\d+\.\s+)?');

/// [text] without its inline Markdown: a link by its words, no images,
/// tags or emphasis marks.
String _inline(String text) => text
    .replaceAll(_image, '')
    .replaceAllMapped(_link, (m) => m[1]!)
    .replaceAll(_tag, '')
    .replaceAll(_marks, '')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// A line of text as it reads; null for what is not read (a comment, a
/// table's rule, an image alone).
String? _plainLine(String line) {
  final t = line.trim();
  if (t.startsWith('<!--') || RegExp(r'^\|?[\s:|-]+\|?$').hasMatch(t)) {
    return null;
  }
  return _inline(t.replaceFirst(_block, '').replaceAll('|', ' '));
}
