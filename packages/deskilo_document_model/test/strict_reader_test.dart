// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the reader passes over in silence is refused when a design is checked, and still printed when it is stored.
import 'package:deskilo_document_model/deskilo_document_model.dart';
import 'package:test/test.dart';

/// [inner] as the content of a layout.
String _layout(String inner) => '<report-layout>$inner</report-layout>';

/// Expects that the strict reader refuses [xml] with [error] at [place], and that the tolerant one reads it.
void _refused(String xml, LayoutError error, String place) {
  expect(() => parseLayoutXml(xml), returnsNormally, reason: 'printing stays tolerant: $xml');
  expect(
    () => parseLayoutXml(xml, strict: true),
    throwsA(isA<LayoutException>()
        .having((e) => e.error, 'error', error)
        .having((e) => e.detail, 'detail', contains(place))),
    reason: xml,
  );
}

/// A layout in which [element] carries [attribute], and what else it needs to be read.
String _with(String element, String attribute) {
  final needed = switch (element) {
    LayoutXml.image when !attribute.startsWith('name=') => 'name="a" ',
    LayoutXml.recipient when !attribute.startsWith('window=') => 'window="fr" ',
    _ => '',
  };
  if (element == LayoutXml.root) return '<report-layout $attribute/>';
  final written = '<$element $needed$attribute/>';
  return _layout(switch (element) {
    LayoutXml.recipient || LayoutXml.header || LayoutXml.continuation || LayoutXml.body || LayoutXml.footer => written,
    LayoutXml.col || LayoutXml.row => '<body><table>$written</table></body>',
    LayoutXml.cell => '<body><table><row>$written</row></table></body>',
    LayoutXml.column => '<body><columns>$written</columns></body>',
    _ => '<body>$written</body>',
  });
}

void main() {
  test('the attributes of the vocabulary are the ones the reader reads', () {
    final all = {for (final list in LayoutXml.attributes.values) ...list};
    for (final MapEntry(key: element, value: known) in LayoutXml.attributes.entries) {
      for (final name in all) {
        // the name of a picture is any text: the one attribute with no wrong value, and the one that must stand there
        if (element == LayoutXml.image && name == LayoutXml.attrName) {
          expect(() => parseLayoutXml(_layout('<body><image/></body>')), throwsA(isA<LayoutException>()));
          continue;
        }
        final read = throwsA(isA<LayoutException>());
        expect(() => parseLayoutXml(_with(element, '$name="?!"')), known.contains(name) ? read : returnsNormally,
            reason: '<$element $name>');
      }
    }
  });

  test('every element of the content has its attributes in the list', () {
    expect(LayoutXml.attributes.keys, containsAll(LayoutXml.content));
    expect(LayoutXml.attributes.keys, containsAll(LayoutXml.zones));
  });

  test('an attribute the reader does not read is refused on every element', () {
    for (final element in LayoutXml.attributes.keys) {
      _refused(_with(element, 'colour="red"'), LayoutError.badAttribute, '/@colour');
    }
    _refused(_layout('<body><box><columns><column><text colour="red">a</text></column></columns></box></body>'),
        LayoutError.badAttribute, 'report-layout/body/box/columns/column/text/@colour');
  });

  test('text straight in a zone or in the root is refused with its words', () {
    for (final zone in LayoutXml.zones) {
      _refused(_layout('<$zone>\n  Thank you\n  <text>a</text></$zone>'), LayoutError.looseText,
          'report-layout/$zone: Thank you');
    }
    _refused(_layout('<body/>Thank you'), LayoutError.looseText, 'report-layout: Thank you');
    _refused(_layout('<body><![CDATA[Thank you]]></body>'), LayoutError.looseText, 'report-layout/body: Thank you');
  });

  test('a second zone of the same name and a second recipient are refused', () {
    for (final zone in LayoutXml.zones) {
      _refused(_layout('<$zone/><$zone/>'), LayoutError.doubledZone, 'report-layout/$zone');
    }
    _refused(_layout('<recipient window="fr"/><recipient window="din"/>'), LayoutError.doubledZone,
        'report-layout/recipient');
  });

  test('blank lines, comments and every attribute of the list pass strictly', () {
    const xml = '''
<report-layout version="1" page="A4" margin="20mm" margin-top="10mm" margin-bottom="10mm">
  <!-- the head -->
  <header height="20mm" y="1mm"><image name="logo" fit="contain" align="right" x="1mm" y="1mm" w="1mm" h="1mm"/></header>

  <recipient window="fr" x="1mm" y="1mm" w="1mm" h="1mm"/>
  <body y="90mm">
    <text style="body" align="left" bold="true">a</text><rule/><spacer size="4mm"/>
    <table><col w="50%" align="left"/><row bold="true"><cell align="left">a</cell></row></table>
    <columns><column><markup>a</markup></column></columns><box><text>a</text></box>
  </body>
</report-layout>''';
    expect(() => parseLayoutXml(xml, strict: true), returnsNormally);
  });
}
