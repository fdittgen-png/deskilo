// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A layout survives its file: what is exported comes back as it was stored, with its loops, conditions, comments and blank
// lines, and a layout that cannot be read says where.
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/report_design_file.dart';
import 'package:deskilo/features/money/domain/report_kind.dart';
import 'package:deskilo/features/money/domain/report_layout/layout_render.dart';
import 'package:deskilo/features/money/domain/report_layout_file.dart';
import 'package:deskilo/features/money/domain/report_till_layouts.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_layout_defaults.dart';
import 'package:deskilo_document_model/layout_model.dart';
import 'package:deskilo_document_model/layout_units.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two loops, a condition with "<", a placeholder in an attribute, a comment, blank lines, a bare number as a length.
const _living = '''
<report-layout page="A4" margin="20">
  <!-- the head: <report-layout> is only named here -->

  <header height="25mm"><text align="{% if number == "" %}left{% else %}right{% endif %}">{{ workspace }}</text></header>
  <body y="90mm">
    <table>
      <col w="70%"/><col w="30%" align="right"/>
      {% for line in lines %}
      <row><cell>{{ line.label }}</cell><cell>{{ line.amount }}</cell></row>
      {% endfor %}

      {% for v in vat %}<row><cell>{{ v.rate }}</cell><cell>{{ v.amount }}</cell></row>{% endfor %}
    </table>
    {% if reminder_level < 2 %}<text>A &amp; B</text>{% endif %}
  </body>
</report-layout>''';

/// The file of [layoutXml], a layout of the document [kindId].
String _export(String layoutXml, {String kindId = 'invoice', Map<String, String> texts = const {}}) =>
    buildReportLayoutFile(
      kind: reportKindById(kindId, reminderLevels: 9)!,
      language: 'fr',
      workspaceName: 'Atelier & Co',
      layoutXml: layoutXml,
      exportedAt: DateTime.utc(2026, 12, 23),
      texts: texts,
    );

/// Reads [content] as the import of the app does, with the full sample.
ReportLayoutFile _import(String content) =>
    parseReportLayoutFile(content, sample: sampleReportData(englishL10n), reminderLevels: 9);

/// Expects that a file with [layoutXml] is refused with [error] at [place].
void _refused(String layoutXml, LayoutError error, String place) {
  final file = _export(layoutXml);
  expect(file, contains(layoutXml.trim()), reason: 'it is exported as it is');
  expect(
    () => _import(file),
    throwsA(isA<LayoutException>()
        .having((e) => e.error, 'error', error)
        .having((e) => e.place, 'place', place)),
    reason: layoutXml,
  );
}

void main() {
  group('the layout comes back as it was stored', () {
    /// Exports, imports and exports [layoutXml] again.
    void roundTrip(String layoutXml, String kindId) {
      final first = _export(layoutXml, kindId: kindId, texts: const {'greeting': 'Merci & à bientôt', 'terms': 'Trente jours.\n\nMerci.'});
      final back = _import(first);
      expect(back.layoutXml, layoutXml.trim(), reason: kindId);
      expect(back.kindId, kindId);
      expect(_export(back.layoutXml, kindId: kindId, texts: back.texts), first, reason: kindId);
    }

    test('with loops, conditions, a placeholder in an attribute, a comment and blank lines', () {
      roundTrip(_living, 'invoice');
    });

    test('for every letter, on both sides of the window', () {
      for (final kind in reportKinds(reminderLevels: 3)) {
        for (final country in ['FR', 'DE']) {
          final xml = resolveLayoutXmlFor(
              template: InvoicePdfTemplate.empty, kindId: kind.id, letterStandard: true, countryCode: country, l10n: englishL10n);
          if (xml != null) roundTrip(xml, kind.id);
        }
      }
    });

    test('for every layout of the till', () {
      for (final id in ['till_receipt', 'till_day_report']) {
        for (final paper in reportKindById(id)!.papers) {
          roundTrip(defaultTillLayoutXml(id, paper: paper), id);
        }
      }
    });

    test('and an empty one', () => roundTrip('<report-layout/>', 'invoice'));
  });

  test('an invoice of five lines prints five lines after export and import', () {
    final back = _import(_export(_living)).layoutXml;
    final document = renderLayoutDocument(back, {
      'lines': [
        for (var i = 1; i <= 5; i++) {'label': 'Line $i', 'amount': '$i,00 €'},
      ],
      'vat': const <Object>[],
    });
    final table = document.body.children.whereType<LayoutTable>().single;
    expect([for (final row in table.rows) row.cells.first.text], [for (var i = 1; i <= 5; i++) 'Line $i']);
  });

  test('a file made before the layout was kept as text is read as before', () {
    // as the app wrote it: indented, the lengths with their units
    const old = '''
<?xml version="1.0" encoding="UTF-8"?>
<deskilo-report-layout schema="deskilo.report-layout" version="1" kind="invoice" language="de" workspace="Demo" exported-at="2026-09-05T00:00:00.000Z">
  <!--
HOW TO EDIT THIS FILE

Only the <report-layout> element and the optional <texts> element are
read on import.
-->
  <texts>
    <text key="greeting">Vielen Dank &amp; bis bald</text>
  </texts>
  <report-layout version="1" page="A4" margin="20mm">
    <body>
      <text>{{ text.greeting }}</text>
    </body>
  </report-layout>
</deskilo-report-layout>
''';
    final back = _import(old);
    expect(back.texts, {'greeting': 'Vielen Dank & bis bald'});
    expect(back.language, 'de');
    expect(back.layoutXml, startsWith('<report-layout version="1"'));
    expect(back.layoutXml, endsWith('</report-layout>'));
    expect(renderLayoutDocument(back.layoutXml, const {}).margin, const Length(20, LengthUnit.mm));
  });

  group('a layout that cannot be read is exported, and refused on import with its place', () {
    test('an element that is not closed', () {
      _refused('<report-layout><body>\n  <text>a</body>\n</report-layout>', LayoutError.malformed, '<text>a</body>');
    });

    test('a layout without its end', () {
      expect(() => _import(_export('<report-layout><body>')),
          throwsA(isA<LayoutException>().having((e) => e.error, 'error', LayoutError.malformed)));
    });

    test('an element, an attribute and a unit no layout has', () {
      _refused('<report-layout><body><blink/></body></report-layout>', LayoutError.unknownElement,
          'report-layout/body/blink');
      _refused('<report-layout><body><text colour="red">a</text></body></report-layout>', LayoutError.badAttribute,
          'report-layout/body/text/@colour');
      _refused('<report-layout><body><text align="middle">a</text></body></report-layout>', LayoutError.badAttribute,
          'report-layout/body/text/@align="middle"');
      _refused('<report-layout><body><text x="3in">a</text></body></report-layout>', LayoutError.badUnit,
          'report-layout/body/text/@x="3in"');
      _refused('<report-layout page="Legal"/>', LayoutError.badAttribute, 'report-layout/@page="Legal"');
    });

    test('loose text and a second zone', () {
      _refused('<report-layout><body>Thank you</body></report-layout>', LayoutError.looseText,
          'report-layout/body: Thank you');
      _refused('<report-layout><body/><body/></report-layout>', LayoutError.doubledZone, 'report-layout/body');
    });

    test('text and conditions beside the layout, which the import would lose', () {
      final file = _export('<report-layout><body/></report-layout>');
      for (final (written, place) in [
        (file.replaceFirst('<report-layout><', '{% if number %}\n<report-layout><'), '{% if number %}'),
        (file.replaceFirst('</report-layout>', '</report-layout>Thank you'), 'Thank you'),
      ]) {
        expect(written, isNot(file));
        expect(
          () => _import(written),
          throwsA(isA<LayoutException>()
              .having((e) => e.error, 'error', LayoutError.looseText)
              .having((e) => e.place, 'place', 'deskilo-report-layout: $place')),
        );
      }
    });

    test('a placeholder or a condition that cannot be read', () {
      _refused('<report-layout><body><text>{{ number }}</text>{% if total < %}<rule/>{% endif %}</body></report-layout>',
          LayoutError.liquid, '{% if total < %}');
      _refused('<report-layout><body><text>{{ number | sparkle }}</text></body></report-layout>', LayoutError.liquid,
          '{{ number | sparkle }}');
    });

    test('a fault that only the sample or only an empty document shows', () {
      _refused('<report-layout><body>{% if number != "" %}<blink/>{% endif %}</body></report-layout>',
          LayoutError.unknownElement, 'report-layout/body/blink');
      _refused('<report-layout><body>{% if number == "" %}<blink/>{% endif %}</body></report-layout>',
          LayoutError.unknownElement, 'report-layout/body/blink');
    });
  });

  test('a file that is no layout file is refused as before', () {
    /// The refusal of [content].
    ReportDesignError errorOf(String content) {
      try {
        _import(content);
      } on ReportDesignException catch (e) {
        return e.error;
      }
      fail('it was read: $content');
    }

    expect(errorOf('nope'), ReportDesignError.malformed);
    expect(errorOf('<report-layout><body/></report-layout>'), ReportDesignError.notADesignFile);
    expect(errorOf(_export(_living).replaceFirst(RegExp(r'<report-layout page[\s\S]*</report-layout>'), '')),
        ReportDesignError.invalidDesign);
    expect(errorOf(_export(_living).replaceFirst(' version="1" kind', ' version="2" kind')),
        ReportDesignError.unsupportedVersion);
  });
}
