// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- the DEFAULT positioned layouts of the till's receipt and its day report, on a roll of 80 or 58 mm: one page
// as long as what it carries, the business and the title centred, the lines with their amounts on the right, the tax
// and the total (#4436: a traced line names the track IDs it took), the tenders and the change, the copy's mark above it all and the thanks below. The words arrive in the
// data (tillReportData), as they do on the receipt printer, so the layout carries none of its own. Pure Dart: the CLI
// prints them too.
library;

import 'package:deskilo_document_model/paper.dart';

import 'till_report_data.dart';

/// Whether [kindId] is one of the till's documents.
bool isTillReportKind(String kindId) => tillReportKindIds.contains(kindId);

/// The default layout of the till's document [kindId] on [paper] (a roll). A narrower roll keeps the same type and the
/// same order; its margins are smaller. #4367 -- the day report is also printed on A4, to be filed with the books.
String defaultTillLayoutXml(String kindId, {Paper paper = Paper.roll80}) {
  if (paper == Paper.a4) {
    assert(kindId == 'till_day_report', 'of the till documents only the day report is printed on A4');
    return _dayReportOnA4;
  }
  assert(paper.roll, 'a till document is printed on a roll');
  final side = paper == Paper.roll58 ? '2mm' : '3mm';
  return '''<report-layout version="1" page="${paper.wire}" margin="$side" margin-top="4mm" margin-bottom="6mm">

  <header>
    {% if receipt_copy != "" %}<text style="heading" align="center">{{ receipt_copy }}</text>{% endif %}
    <text style="subheading" align="center" bold="true">{{ workspace }}</text>
    <text style="small" align="center">{{ receipt_title }}</text>
    <text style="small" align="center">{{ issued }}</text>
    {% if receipt_customer != "" %}<text style="small" align="center">{{ receipt_customer }}</text>{% endif %}
    {% if receipt_seller != "" %}<text style="small" align="center">{{ receipt_seller }}</text>{% endif %}
    <rule/>
  </header>

  <body>
    <table>
      <col w="68%"/>
      <col w="32%" align="right"/>
      {% for line in lines %}
      <row><cell>{{ line.label }}{% if line.detail != "" %} · {{ line.detail }}{% endif %}{% if line.track_ids != nil and line.track_ids != "" %} ({{ line.track_ids }}){% endif %}</cell><cell>{{ line.amount }}</cell></row>
      {% endfor %}
    </table>
    <rule/>
    <table>
      <col w="60%"/>
      <col w="40%" align="right"/>
      <row><cell>{{ receipt_tax_label }}</cell><cell>{{ receipt_tax }}</cell></row>
      {% for t in receipt_tax_split %}
      <row><cell>  {{ t.label }}</cell><cell>{{ t.amount }}</cell></row>
      {% endfor %}
      <row bold="true"><cell>{{ receipt_total_label }}</cell><cell>{{ total }}</cell></row>
      {% for t in receipt_tenders %}
      <row><cell>{{ t.label }}</cell><cell>{{ t.amount }}</cell></row>
      {% endfor %}
      {% if receipt_change != "" %}<row><cell>{{ receipt_change_label }}</cell><cell>{{ receipt_change }}</cell></row>{% endif %}
    </table>
    {% if receipt_note != "" %}<text>{{ receipt_note }}</text>{% endif %}
  </body>

  <footer>
    {% if receipt_footer != "" %}<text style="small" align="center">{{ receipt_footer }}</text>{% endif %}
  </footer>

</report-layout>
''';
}

/// #4367 -- the day report on an A4 sheet: the title and the business at the top left, the same lines and figures as on
/// the roll, the amounts in a right-hand column, the business and the title again at the foot of each sheet.
const String _dayReportOnA4 = '''<report-layout version="1" page="A4" margin="20mm" margin-top="18mm" margin-bottom="18mm">

  <header>
    <text style="heading" bold="true">{{ receipt_title }}</text>
    <text style="subheading">{{ workspace }}</text>
    <text style="small">{{ issued }}</text>
    <rule/>
  </header>

  <body>
    <table>
      <col w="128mm"/>
      <col w="42mm" align="right"/>
      {% for line in lines %}
      <row><cell>{{ line.label }}{% if line.detail != "" %} · {{ line.detail }}{% endif %}</cell><cell>{{ line.amount }}</cell></row>
      {% endfor %}
    </table>
    <rule/>
    <table>
      <col w="102mm"/>
      <col w="68mm" align="right"/>
      <row><cell>{{ receipt_tax_label }}</cell><cell>{{ receipt_tax }}</cell></row>
      <row bold="true"><cell>{{ receipt_total_label }}</cell><cell>{{ total }}</cell></row>
      {% for t in receipt_tenders %}
      <row><cell>{{ t.label }}</cell><cell>{{ t.amount }}</cell></row>
      {% endfor %}
    </table>
  </body>

  <footer height="14mm">
    <rule/>
    <text style="small">{{ workspace }} · {{ receipt_title }}</text>
    {% if receipt_footer != "" %}<text style="small">{{ receipt_footer }}</text>{% endif %}
  </footer>

</report-layout>
''';
