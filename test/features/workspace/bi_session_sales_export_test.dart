// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The three amounts of the classes in an export: the exact week and the filter that were asked, a line for each currency,
// what was sold and not used beside the invoiced amount only, and words where there is no amount.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/bi_export_question.dart';
import 'package:deskilo/features/workspace/domain/bi_query.dart';
import 'package:deskilo/features/workspace/domain/bi_report_definition.dart';
import 'package:deskilo/features/workspace/domain/bi_report_export.dart';
import 'package:deskilo/features/workspace/domain/bi_report_pdf.dart';
import 'package:deskilo/features/workspace/domain/bi_report_print.dart';
import 'package:deskilo/features/workspace/domain/bi_report_snapshot.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/bi_print_strings_l10n.dart';
import 'package:deskilo/features/workspace/providers/bi_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../helpers/pdf_text.dart';

const _week = BiPeriod(BiGrain.week, 2026, 27);
const _three = [salesInvoicedKpiId, salesReceivedKpiId, sessionsValueKpiId];
const _nothing = 'Nothing was sold or used in this period.';
const _few = 'Figures of a few customers are not shown one by one.';
const _yoga = [BiReportFilter('service', 'eq', 'y')];

final _words = biPrintStringsOf(AppLocalizationsEn(), 'en', wall: (at) => at, format: const AppFormat(locale: 'en', currencyCode: 'GBP', clock: ClockPref.h24));

/// [text] with every space the number format writes as a plain one.
String _plain(String text) => text.replaceAll(RegExp(r'\s+'), ' ');

/// One currency of an answer, with the part the filter names.
Map<String, Object?> _currency(String code, int invoiced, int received, int value, {int notUsed = 0, int membership = 0}) {
  final amounts = {'invoiced_minor': invoiced, 'received_minor': received, 'value_minor': value};
  return {
    'currency': code, ...amounts, 'not_used_minor': notUsed, 'not_allocated_minor': membership, //
    'parts': [{'key': 'y', 'name': 'Yoga', ...amounts}],
  };
}

/// The week worked out for the page: pounds with a pass half used and a membership, and francs beside them.
final _pounds = _currency('GBP', 71900, 66000, 58900, notUsed: 6000, membership: 5900);
final _francs = _currency('CHF', 2500, 0, 2500);

/// A report with a card, or a table, for each of [ids], narrowed to [filters].
BiReportDefinition _report(List<String> ids, {List<BiReportFilter> filters = const [], BiVisualType type = BiVisualType.kpi}) => BiReportDefinition(
  period: const BiReportPeriod.relative(BiGrain.month, 0),
  filters: filters,
  pages: [
    BiReportPage(id: 'p1', title: 'Money', visuals: [
      for (final (i, id) in ids.indexed) BiReportVisual(id: 'v$i', type: type, metricId: id, layout: BiVisualLayout(order: i)),
    ]),
  ],
);

/// What an export of [report] asks for the week.
BiSnapshotPlan _plan(BiReportDefinition report) =>
    biSnapshotPlan(report, period: _week, seriesLength: 2, window: biInterval, limit: 60);

/// The export of [report] as the server answers it: [currencies] for the amounts, or not at all when [absent].
BiReportSnapshot _snapshot(
  BiReportDefinition report,
  List<Map<String, Object?>> currencies, {
  List<String> reasons = const [],
  bool absent = false,
}) {
  final plan = _plan(report);
  Map<String, Object?> answer(BiBatchRequest r) => absent
      ? {'request_key': r.key, 'ok': false, 'code': PgCode.featureNotSupported, 'message': 'no'}
      : {
          'request_key': r.key, 'metric_id': r.metricId, 'ok': true, 'metric_version': 1, //
          'result': {
            'cut': r.sessions?.cut?.name, 'computed_at': '2026-07-10T12:00:00Z', 'currencies': currencies, //
            'parts_overlap': false, 'quality': [if (reasons.contains('group_too_small')) 'unavailable'], 'reasons': reasons,
          },
        };
  return biReportSnapshotOf(
    plan,
    {
      'computed_at': '2026-07-10T12:00:00Z', 'workspace_id': 'ws', 'hash': 'ab12' * 16, 'format': 'csv', //
      'results': [for (final r in plan.requests) answer(r)],
    },
    source: const BiSnapshotSource(workspaceId: 'ws', workspaceName: 'Studio', reportName: 'Money'),
    format: BiExportFormat.csv,
  );
}

/// The figures table of the CSV, one map for each row by its column.
List<Map<String, String>> _csv(BiReportSnapshot s) {
  final text = utf8.decode(biExportCsv(s, _words.formats.metricTitle, words: _words).sublist(3));
  final lines = const LineSplitter().convert(text.split('\r\n\r\n').last.trim());
  List<String> cells(String line) => [
    for (final m in RegExp('(?:^|,)(?:"((?:[^"]|"")*)"|([^,]*))').allMatches(line)) m.group(1) ?? m.group(2)!,
  ];
  return [for (final l in lines.skip(1)) Map.fromIterables(cells(lines.first), cells(l))];
}

/// Every cell of the workbook.
String _book(BiReportSnapshot s) => [
  for (final f in ZipDecoder().decodeBytes(biExportWorkbook(s, _words.formats.metricTitle, words: _words)).files)
    if (f.name.endsWith('.xml')) utf8.decode(f.content as List<int>),
].join('\n');

/// The words a reader of the printed export sees.
Future<String> _pdf(BiReportSnapshot s) async {
  pw.Font font(String face) => pw.Font.ttf(ByteData.sublistView(File('assets/fonts/Roboto-$face.ttf').readAsBytesSync()));
  final bytes = await buildBiPrintPdf(biPrintDocument(s, _words), fonts: (base: font('Regular'), bold: font('Bold')), pageLabel: 'Page');
  return _plain(pdfPageLines(bytes).join(' '));
}

/// The figures of the preview: title, value and note.
List<(String, String, String)> _shown(BiReportSnapshot s) => [
  for (final b in biPrintDocument(s, _words).sections.single.blocks.cast<BiPrintFigure>())
    (b.title, _plain(b.value), _plain(b.note)),
];

void main() {
  setUpAll(() => initializeDateFormatting('en'));

  test('the three amounts are one question over the exact week and the filter, under a name the report holds', () {
    final plan = _plan(_report([salesReceivedKpiId, salesInvoicedKpiId], filters: _yoga));
    expect(plan.leftOut, isEmpty);
    final json = plan.requests.single.toJson();
    expect((json['metric_id'], json['function']), (salesReceivedKpiId, sessionSalesFunction));
    final week = biInterval(_week);
    expect((json['from'], json['to']), (week.from.toUtc().toIso8601String(), week.to.toUtc().toIso8601String()));
    expect((json['cut'], json['filter_by'], json['filter_value']), ('service', 'service', 'y'));
    final both = _plan(_report([fillRateKpiId, sessionsValueKpiId]));
    expect([for (final r in both.requests) r.metricId], [fillRateKpiId, sessionsValueKpiId]);
  });

  test('two currencies stand as lines of their own, in the preview, on paper, in the data and in the workbook', () async {
    final s = _snapshot(_report(_three, filters: _yoga), [_pounds, _francs]);
    const at = ' · Service = Yoga';
    expect([for (final (title, value, _) in _shown(s)) (title, value)], [
      ('Invoiced for classes$at', '£719.00'), ('Invoiced for classes$at', 'CHF25.00'), //
      ('Received for classes$at', '£660.00'), ('Received for classes$at', 'CHF0.00'),
      ('Worth of the classes$at', '£589.00'), ('Worth of the classes$at', 'CHF25.00'),
    ]);
    final rows = _csv(s);
    expect([for (final r in rows) (r['metric_id'], r['currency'], r['value'], r['scope'])], [
      for (final (id, gbp, chf) in [(salesInvoicedKpiId, '71900', '2500'), (salesReceivedKpiId, '66000', '0'), (sessionsValueKpiId, '58900', '2500')]) ...[
        (id, 'GBP', gbp, 'Service = Yoga'), (id, 'CHF', chf, 'Service = Yoga'), //
      ],
    ]);
    expect(rows.map((r) => (r['from'], r['to'])).toSet(), {('2026-06-29', '2026-07-05')});
    final paper = await _pdf(s);
    for (final amount in ['£719.00', 'CHF25.00', '£660.00', 'CHF0.00', '£589.00']) {
      expect(paper, contains(amount));
    }
    final book = _book(s);
    expect(book, allOf(contains('<v>71900</v>'), contains('<v>2500</v>'), contains('<v>66000</v>'), contains('<v>58900</v>')));
    // no sum of the currencies and none of the three amounts
    for (final sum in ['74400', '196800', '201800']) {
      expect(book, isNot(contains(sum)));
      expect(rows.expand((r) => r.values), isNot(contains(sum)));
    }
  });

  test('what was sold and not used and the memberships stand with the invoiced amount, and with no other', () async {
    final s = _snapshot(_report(_three), [_pounds, _francs]);
    const words = 'Sold, not used yet: £60.00 · For memberships, not shared per visit: £59.00';
    final notes = [for (final (_, _, note) in _shown(s)) note];
    expect(notes.first, contains(words));
    expect(notes.skip(1).where((n) => n.contains('Sold') || n.contains('memberships')), isEmpty);
    expect(await _pdf(s), contains('Sold, not used yet: £60.00'));
    final rows = _csv(s);
    expect((rows.first['not_used'], rows.first['not_allocated'], _plain(rows.first['note']!)), ('6000', '5900', words));
    expect((rows[1]['not_used'], rows[1]['not_allocated']), ('0', '0'));
    expect({for (final r in rows.skip(2)) (r['not_used'], r['not_allocated'])}, {('', '')});
    expect(_book(s), allOf(contains('<v>6000</v>'), contains('<v>5900</v>')));
  });

  test('withheld and missing are words and never a number', () async {
    for (final (reasons, words) in [(['group_too_small'], _few), (['nothing_sold'], _nothing)]) {
      final s = _snapshot(_report(_three), const [], reasons: reasons);
      expect(s.partial, isTrue);
      for (final (_, value, note) in _shown(s)) {
        expect(value, '—');
        expect(note, contains(words));
      }
      for (final r in _csv(s)) {
        expect((r['value'], r['numerator'], r['currency'], r['status'], r['note']), ('', '', '', 'none', words));
      }
      expect(_book(s), allOf(contains(words), isNot(contains('group_too_small'))));
      expect(await _pdf(s), contains(words));
    }
  });

  test('a table gives each week its line, and each currency of it', () {
    final s = _snapshot(_report([salesInvoicedKpiId], type: BiVisualType.table), [_pounds, _francs]);
    final table = biPrintDocument(s, _words).sections.single.blocks.single as BiPrintTable;
    expect([for (final r in table.rows) _plain(r[1])], ['£719.00', 'CHF25.00', '£719.00', 'CHF25.00']);
    expect(_plain(table.rows.first.last), contains('Sold, not used yet: £60.00'));
  });

  test('a server without the amounts leaves nothing to export, and no number', () {
    expect(
      () => _snapshot(_report(_three), const [], absent: true),
      throwsA(isA<BiExportRefused>().having((e) => e.failure, 'failure', BiExportFailure.empty)),
    );
  });

  test('the export of an amount asks for the right to the finances, and to people for one teacher', () {
    final all = WorkspacePermission.values.toSet();
    const teacher = [(metricId: salesInvoicedKpiId, filter: BiReportFilter('practitioner', 'eq', 'ana'))];
    expect(biMayExport(teacher, all), isTrue);
    for (final gone in [WorkspacePermission.viewFinances, WorkspacePermission.viewPersonalData, WorkspacePermission.exportData]) {
      expect(biMayExport(teacher, {...all}..remove(gone)), isFalse, reason: gone.name);
    }
  });
}
