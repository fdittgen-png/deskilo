// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A design is text a person wrote or got from somebody: it may not ask the template engine for endless work, and a check of
// it says which block is not closed.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_layout/bounded_template.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:deskilo_document_model/layout_xml.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquify/liquify.dart' show FilterRegistry;

/// A layout with [inner] in its body.
String _layout(String inner) => '<report-layout><body>$inner</body></report-layout>';

/// Expects that filling a layout with [inner] is refused at [place], when it prints and when it is checked.
void _refused(String inner, String place) {
  for (final strict in [false, true]) {
    expect(
      () => renderLayoutDocument(_layout(inner), const {}, strict: strict),
      throwsA(isA<LayoutException>()
          .having((e) => e.error, 'error', LayoutError.liquid)
          .having((e) => e.place, 'place', place)),
      reason: '$inner, strict: $strict',
    );
  }
}

/// Expects that a check refuses a layout with [inner] at [place], while printing goes on accepting it.
void _refusedByTheCheck(String inner, String place, {LayoutError error = LayoutError.liquid}) {
  expect(() => renderLayoutDocument(_layout(inner), const {}), returnsNormally, reason: 'printing: $inner');
  expect(
    () => renderLayoutDocument(_layout(inner), const {}, strict: true),
    throwsA(isA<LayoutException>().having((e) => e.error, 'error', error).having((e) => e.place, 'place', place)),
    reason: inner,
  );
}

/// How many texts the body of a layout with [inner] has.
int _texts(String inner) =>
    renderLayoutDocument(_layout(inner), const {}, strict: true).body.children.whereType<LayoutText>().length;

void main() {
  group('a design cannot ask for endless work', () {
    test('a loop over more numbers than a page can hold', () {
      _refused('{% for i in (1..20000) %}<text>a</text>{% endfor %}', '{% for i in (1..20000) %}');
    });

    test('a loop that no memory could hold is refused at once', () {
      _refused('{% for i in (1..9999999999) %}{% endfor %}', '{% for i in (1..9999999999) %}');
      final ends = '9' * 400;
      _refused('{% for i in ($ends..$ends) %}{% endfor %}', '{% for i in (${ends.substring(0, 67)}…');
      expect(
        renderReportBands(bands: const ReportBands(body: '{% for i in (1..9999999999) %}{% endfor %}'), data: const {}),
        isNull,
      );
    });

    test('loops inside each other count together', () {
      _refused(
        '{% for i in (1..1000) %}{% for j in (1..1000) %}{% endfor %}{% endfor %}',
        '{% for j in (1..1000) %}',
      );
    });

    test('a loop whose ends are not written as numbers', () {
      _refused('{% assign n = 5 %}{% for i in (1..n) %}{% endfor %}', '{% for i in (1..n) %}');
    });

    test('the tag that repeats its content', () {
      _refused('{% repeat 20000 %}a{% endrepeat %}', '{% repeat 20000 %}');
      _refused('{% assign n = 5 %}{% repeat n %}a{% endrepeat %}', '{% repeat n %}');
    });

    test('a loop behind a text that looks like the end of a tag, and in the lines of a liquid tag', () {
      _refused(
        '{% assign a = "%}" %}{% for i in (1..20000) %}{% endfor %}',
        '{% for i in (1..20000) %}',
      );
      _refused('{% # it\'s %}{% for i in (1..20000) %}{% endfor %}', '{% for i in (1..20000) %}');
      _refused('{% liquid\nfor i in (1..20000)\nendfor %}', '{% for i in (1..20000) %}');
    });

    test('a few numbers still print', () {
      expect(_texts('{% for i in (1..3) %}<text>{{ i }}</text>{% endfor %}'), 3);
    });

    test('dots outside a loop are no loop', () {
      expect(_texts('<text>Seite (1..n) …</text>{{ none | default: "<text>(a..b)</text>" }}'), 2);
      expect(_texts('{% raw %}<text>{% for i in (1..n) %}</text>{% endraw %}'), 1);
      expect(_texts('{% comment %}(1..n) {% if %}{% endcomment %}<text>a</text>'), 1);
    });

    test('a source that is too long is refused before the engine reads it', () {
      final long = _layout('{% nonsense %}${'<text>a</text>' * 80000}');
      expect(long.length, greaterThan(layoutMaxSourceLength));
      expect(
        () => renderLayoutDocument(long, const {}),
        throwsA(isA<LayoutException>()
            .having((e) => e.error, 'error', LayoutError.liquid)
            .having((e) => e.cause, 'an error of the engine', isNull)),
      );
    });

    test('in a band it is a design that failed: the built-in one takes its place, and the designer says why', () {
      const bands = ReportBands(body: '{% for i in (1..20000) %}a{% endfor %}');
      expect(renderReportBands(bands: bands, data: const {}), isNull);
      expect(reportBandsError(bands: bands, data: const {}), contains('(1..20000)'));
      const few = ReportBands(body: '{% for i in (1..3) %}a\n{% endfor %}');
      expect(renderReportBands(bands: few, data: const {})!.body, hasLength(greaterThanOrEqualTo(3)));
    });
  });

  group('a design cannot ask for endless work, however it asks', () {
    /// Expects that [inner] is refused with [data], in a layout and in a band, and soon.
    void refusedAtOnce(String inner, [Map<String, Object?> data = const {}]) {
      final watch = Stopwatch()..start();
      expect(
        () => renderLayoutDocument(_layout(inner), data),
        throwsA(isA<LayoutException>().having((e) => e.cause, 'an error of the engine', isNull)),
        reason: inner,
      );
      final bands = ReportBands(body: inner);
      expect(renderReportBands(bands: bands, data: data), isNull, reason: inner);
      expect(reportBandsError(bands: bands, data: data), startsWith('body: '), reason: inner);
      // three runs, on a machine that may be busy: this tells a few seconds from work without an end, no more
      expect(watch.elapsed, lessThan(const Duration(seconds: 30)), reason: inner);
    }

    /// A document of [count] lines.
    Map<String, Object?> lines(int count) => {
          'lines': [
            for (var i = 0; i < count; i++) {'label': 'Desk $i', 'amount': '$i.00'},
          ],
        };

    test('a tag whose name only begins with liquid', () {
      refusedAtOnce('{% liquidfor i in (1..9999999999) %}{% endfor %}');
      refusedAtOnce('{% liquidfor i in (1..9999999999)\nendfor %}');
    });

    test('a loop in a passage of text that the block around it cuts in two', () {
      for (final passage in ['raw', 'comment', 'doc']) {
        const loop = '{% for i in (1..9999999999) %}{% endfor %}';
        refusedAtOnce('{% unless a %}{% $passage %}{% endunless %}$loop{% end$passage %}');
        refusedAtOnce('{% tablerow l in lines %}{% $passage %}{% endtablerow %}$loop{% end$passage %}', lines(2));
        expect(_texts('<text>{% unless a %}{% $passage %}$loop{% end$passage %}{% endunless %}</text>'), 1);
      }
    });

    test('loops inside each other over the lines of a document', () {
      for (final content in ['', 'a', '{{ l.label }}', '{% if l %}a{% endif %}']) {
        refusedAtOnce('${'{% for l in lines %}' * 5}$content${'{% endfor %}' * 5}', lines(100));
      }
      refusedAtOnce('{% capture a %}${'{% for l in lines %}' * 5}${'{% endfor %}' * 5}{% endcapture %}', lines(100));
    });

    test('a value that is put together out of itself', () {
      for (final grow in [
        '{% assign x = x | append: x %}',
        '{% assign x = x | prepend: x %}',
        '{% assign x = x | replace: "a", x %}',
        '{% assign x = x | replace: "", x %}',
        '{% assign x = x | split: "" | join: x %}',
        '{% assign x = x | json %}',
        '{% assign x = x + x %}',
        '{% liquid\nassign x = x | append: x\nassign x = x | append: x %}',
      ]) {
        refusedAtOnce('{% assign x = \'aa"\' %}{% for i in (1..60) %}$grow{% endfor %}');
      }
      for (final grow in ['push', 'unshift', 'concat']) {
        refusedAtOnce('{% assign x = "a,b" | split: "," %}${'{% assign x = x | $grow: x %}' * 40}');
      }
      refusedAtOnce('{% assign x = "a" %}${'{% assign x = x | append: x %}' * 19}{% repeat 1000 %}{{ x }}{% endrepeat %}');
      refusedAtOnce('{% assign x = "a" %}${'{% assign x = x | append: x %}' * 19}'
          '{% for i in (1..1000) %}{% echo x %}{% cycle x, x %}{% endfor %}');
    });

    test('filters that read a long list again and again', () {
      // the work of all filters is counted together, whatever each of them makes of it
      const inner = '{% for i in (1..10000) %}{% assign n = lines | where: "label" | size %}{% endfor %}';
      refusedAtOnce(inner, lines(2000));
    });

    test('a list of groups that each hold a long list', () {
      refusedAtOnce('{% assign g = lines | group_by: "none" %}${'{% assign g = g | concat: g %}' * 12}', lines(2000));
    });

    test('taking characters off the ends of a long text, with the result of the engine', () {
      final long = '${' ' * 200000}a';
      refusedAtOnce('{% for i in (1..10000) %}{% assign s = long | strip: " " | rstrip: "b " %}{% endfor %}', {'long': long});
      final engine = {for (final name in ['strip', 'lstrip', 'rstrip']) name: FilterRegistry.getFilter(name)!};
      for (final text in ['', '  ', ' a b ', 'xxaxbxx', 'abc-cba', '--a--', '\n\ta\u{a0}', 'aaaa', 'c^a]c']) {
        for (final taken in [null, '', ' ', 'x', 'a-c', '-', 'ab', '^', ']', r'\']) {
          for (final MapEntry(key: name, value: filter) in engine.entries) {
            final band = '|{{ text | $name${taken == null ? '' : ': taken'} }}|';
            expect(
              boundedTemplate(band)({'text': text, 'taken': taken}),
              '|${filter(text, [?taken], {})}|',
              reason: '"$text" $name "$taken"',
            );
          }
        }
      }
    });

    test('a condition that a filter reads out of a text', () {
      refusedAtOnce('{{ lines | where_exp: "l", "(1..9999999999)" }}', lines(2));
      refusedAtOnce('{{ lines | find_exp: "l", "l.label | append: l.label" }}', lines(2));
      expect(
        renderReportBands(
          bands: const ReportBands(body: '{{ lines | where_exp: "l", "l.label == \'Desk 1\'" | map: "amount" | join }}'),
          data: lines(3),
        )!
            .body,
        hasLength(1),
      );
    });

    test('hundreds of blocks that are not closed', () {
      for (final open in ['{% if a %}', '{% for l in lines %}', '{% unless a %}', '{% capture a %}', '{% repeat 1 %}']) {
        refusedAtOnce(open * 400);
        refusedAtOnce(open * 6);
        refusedAtOnce('{% unless a %}{% raw %}{% endunless %}${open * 400}{% endraw %}');
      }
    });

    test('blocks that end inside each other', () {
      refusedAtOnce('{% if a %}{% for l in lines %}{% endif %}{% endfor %}' * 40);
    });

    test('a long document with a loop inside the loop still prints, and so does what it collects', () {
      final document = renderLayoutDocument(
        _layout('{% assign all = "" %}{% for l in lines %}{% if l.amount %}<text>{% for i in (1..9) %}{{ i }}{% endfor %} '
            '{{ l.label | append: ": " | append: l.amount }}</text>{% endif %}'
            '{% assign all = all | append: l.label %}{% endfor %}'
            '{% capture sum %}{{ lines | map: "amount" | join: ", " }}{% endcapture %}<text>{{ all }} {{ sum }}</text>'),
        lines(2000),
      );
      final texts = document.body.children.whereType<LayoutText>().toList();
      expect(texts, hasLength(2001));
    });
  });

  group('a check says what printing passes over', () {
    test('a block that is not closed', () {
      for (final open in [
        '{% if a %}',
        '{% unless a %}',
        '{% for l in lines %}',
        '{% case a %}',
        '{% capture a %}',
        '{% comment %}',
        '{% raw %}',
        '{% tablerow l in lines %}',
      ]) {
        _refusedByTheCheck('<text>a</text>$open', open);
      }
    });

    test('a block that is closed without having been opened, or in the wrong place', () {
      expect(
        () => renderLayoutDocument(_layout('<text>a</text>{% endif %}'), const {}, strict: true),
        throwsA(isA<LayoutException>().having((e) => e.place, 'place', '{% endif %}')),
      );
      expect(
        () => renderLayoutDocument(_layout('{% if a %}{% for l in lines %}{% endif %}'), const {}, strict: true),
        throwsA(isA<LayoutException>().having((e) => e.place, 'place', '{% for l in lines %}')),
      );
    });

    test('text that stands straight in an element that holds others', () {
      for (final (inner, place) in [
        ('<box>Thank you</box>', 'box'),
        ('<columns>Thank you<column/></columns>', 'columns'),
        ('<columns><column>Thank you</column></columns>', 'columns/column'),
        ('<table>Thank you<row><cell>a</cell></row></table>', 'table'),
        ('<table><row>Thank you<cell>a</cell></row></table>', 'table/row'),
      ]) {
        _refusedByTheCheck(inner, 'report-layout/body/$place: Thank you', error: LayoutError.looseText);
      }
    });
  });
}
