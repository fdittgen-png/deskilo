// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a line of a report may move: the pure rule that keeps the start
// and the end of a loop, a condition and a column group together.
import 'package:deskilo/features/money/presentation/widgets/report_line_pairs.dart';
import 'package:deskilo/features/money/presentation/widgets/report_visual_line.dart';
import 'package:flutter_test/flutter_test.dart';

/// The lines of [markup], as the visual editor reads them.
List<ReportVisualLine> _lines(String markup) => markup.split('\n').map(ReportVisualLine.parse).toList();

/// Whether line [from] of [markup] may land before line [before].
bool _may(String markup, int from, int before) {
  final lines = _lines(markup);
  final next = List.of(lines);
  final line = next.removeAt(from);
  next.insert(before > from ? before - 1 : before, line);
  return reportMoveKeepsPairs(before: [lines], after: [next]);
}

/// Whether line [from] of [markup] may leave for the end of [other].
bool _mayLeave(String markup, int from, {String other = 'x'}) {
  final lines = _lines(markup);
  final target = _lines(other);
  final next = List.of(lines);
  final line = next.removeAt(from);
  return reportMoveKeepsPairs(before: [lines, target], after: [next, [...target, line]]);
}

void main() {
  test('a line without a tag goes anywhere, into a loop and out of it', () {
    const loop = 'a\n{% for l in lines %}\nb | c\n{% endfor %}\nd';
    expect(_may(loop, 0, 3), isTrue);
    expect(_may(loop, 2, 0), isTrue);
    expect(_may(loop, 2, 5), isTrue);
    expect(_mayLeave(loop, 2), isTrue);
  });

  test('the end of a loop never stands before its start, nor in another band', () {
    const loop = 'a\n{% for l in lines %}\nb | c\n{% endfor %}\nd';
    expect(_may(loop, 3, 0), isFalse);
    expect(_may(loop, 3, 1), isFalse);
    expect(_may(loop, 1, 4), isFalse);
    expect(_may(loop, 1, 5), isFalse);
    expect(_mayLeave(loop, 1), isFalse);
    expect(_mayLeave(loop, 3), isFalse);
    // still around a line, in order: the pair is kept
    expect(_may(loop, 1, 0), isTrue);
    expect(_may(loop, 3, 5), isTrue);
  });

  test('loops in loops keep the end that is their own', () {
    const nested = '{% for a in xs %}\nr\n{%- for b in ys -%}\ns\n{% endfor %}\nt\n{% endfor %}\nu';
    expect(_may(nested, 4, 8), isFalse, reason: 'the inner end after the outer end');
    expect(_may(nested, 2, 0), isFalse, reason: 'the inner start before the outer start');
    expect(_may(nested, 6, 3), isFalse, reason: 'the outer end inside the inner loop');
    expect(_may(nested, 2, 1), isTrue);
    expect(_may(nested, 4, 6), isTrue);
  });

  test('a condition keeps its else, and the else its place inside', () {
    const cond = 'a\n{% if x %}\nb\n{% elsif y %}\nc\n{% else %}\nd\n{% endif %}\ne';
    expect(_may(cond, 5, 0), isFalse);
    expect(_may(cond, 5, 9), isFalse);
    expect(_may(cond, 5, 3), isFalse, reason: 'the else before the elsif');
    expect(_mayLeave(cond, 5), isFalse);
    expect(_may(cond, 5, 7), isTrue);
    expect(_may(cond, 2, 7), isTrue);
  });

  test('a whole condition on one line is a line like any other', () {
    const line = '{% if x != "" %}{{ x }}{% endif %}\na\n{% for l in ls %}\nb\n{% endfor %}';
    expect(_may(line, 0, 5), isTrue);
    expect(_may(line, 0, 3), isTrue);
    expect(_mayLeave(line, 0), isTrue);
  });

  test('two columns keep their fences and the split between them', () {
    const columns = 'a\n:::\nleft\n|||\nright\n:::\nb\n:::\nc\n|||\nd\n:::';
    expect(_may(columns, 2, 5), isTrue, reason: 'a line of the first column into the second');
    expect(_may(columns, 3, 2), isTrue, reason: 'the split above a line of its group');
    expect(_may(columns, 3, 1), isFalse, reason: 'the split before its group');
    expect(_may(columns, 3, 7), isFalse, reason: 'the split after its group');
    expect(_may(columns, 5, 8), isFalse, reason: 'the end inside the next group');
    expect(_may(columns, 1, 6), isFalse, reason: 'the start behind the end');
    expect(_mayLeave(columns, 1), isFalse);
    expect(_mayLeave(columns, 3), isFalse);
    expect(_mayLeave(columns, 5), isFalse);
  });

  test('a loop and a column group stand one in the other, never across', () {
    const both = '{% for l in ls %}\nz\n{% endfor %}\n:::\na\n|||\nb\n:::\nc';
    expect(_may(both, 2, 5), isFalse, reason: 'the loop would end in the first column');
    expect(_may(both, 2, 9), isTrue, reason: 'the loop holds the whole group');
    const inside = ':::\n{% if x %}\na\n{% endif %}\n|||\nb\n:::';
    expect(_may(inside, 3, 6), isFalse, reason: 'the condition would run over the split');
  });

  test('a band that is broken already may be repaired', () {
    const broken = '{% endfor %}\na\n{% for l in ls %}\n{% if x %}\nb\n{% endif %}';
    expect(_may(broken, 0, 6), isTrue);
    expect(_may(broken, 5, 3), isFalse, reason: 'the pair beside the fault is still kept');
    expect(_mayLeave('a\n{% endfor %}', 1, other: '{% for l in ls %}\nb'), isTrue);
  });

  test('a tag that is text for the engine is no pair', () {
    const raw = '{% raw %}\n{% for x in y %}\n{% endraw %}\na';
    expect(_may(raw, 1, 4), isTrue);
    expect(_may(raw, 2, 0), isFalse);
  });
}
