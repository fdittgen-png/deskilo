// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1150, #3484 — every number, amount, date and time a member reads goes
// through `AppFormat` (`ref.watch(appFormatProvider)`, or
// `appFormatOf(context)` without a ref): it is the one place that knows the
// member's format locale, clock (12/24h) and time-zone mode. A raw
// `DateFormat.Hm()` shows 14:30 to somebody who chose a 12-hour clock; a raw
// `.toLocal()` shows the device's zone to somebody who chose the workspace's.
//
// An hour of the day (when a place opens, when a class starts) goes the same way:
// `AppFormat.timeOfDay`. `formatTimeOfDay` and `TimeOfDay.format(context)` of the
// platform write it on the clock of the interface language, and there is none in
// the app.
//
// The raw calls left in presentation are COUNTED: each ceiling is the
// measure recorded before #3484's sweeps, and it only goes down. `Hm` and
// `jm` are at 0 since #1150.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/lib_roots.dart';
import 'lint_sources.dart';
import 'literal_ratchet.dart';

/// #3484 — files that format on purpose outside the member's seam: the
/// number of raw calls (the five patterns below, together) each may hold,
/// and its reason — a machine key, a document printed in its own locale, a
/// label baked into stored text in another language. The count only falls.
const _allowed = <String, (int, String)>{
  'lib/features/money/presentation/book_report_actions.dart': (
    2,
    "a document: the book reports print in the document's locale",
  ),
  'lib/features/money/presentation/gobd_procedure_document.dart': (
    1,
    "a document: the GoBD procedure document prints in its own language",
  ),
  'lib/features/money/presentation/invoice_file_paper.dart': (
    1,
    "a document: the invoice files print in the document's locale",
  ),
  'lib/features/money/presentation/invoice_pdf_file_parts.dart': (
    1,
    "a document: the invoice PDF prints in the document's locale",
  ),
  'lib/features/money/presentation/purchase_order_print.dart': (
    3,
    "a document: the purchase order prints in the document's locale",
  ),
  'lib/features/money/presentation/screens/money_screen_ops.dart': (
    0,
    "a machine key: the yyyy-MM period sent to the server",
  ),
  'lib/features/money/presentation/status_report_data.dart': (
    2,
    "a document: the status report prints in the document's locale",
  ),
  'lib/features/money/presentation/usage_report_data.dart': (
    3,
    "a document: the usage report prints in the document's locale",
  ),
  'lib/features/money/presentation/vat_report_actions.dart': (
    2,
    "a document: the VAT report prints in the document's locale",
  ),
  'lib/features/profile/presentation/screens/developer_screen.dart': (
    1,
    "machine stamps: file names and the raw developer log, never a member-facing date",
  ),
  'lib/features/workspace/presentation/bi_print_strings_l10n.dart': (
    4,
    "a document: the printed analytics in the document's locale",
  ),
  'lib/features/workspace/presentation/config_pdf_lines.dart': (
    2,
    "a document: the configuration PDF prints in the document's locale",
  ),
  'lib/features/workspace/presentation/screens/workspace_settings_backup.dart': (
    1,
    "a document: the space-code sheet's cover prints its issue date",
  ),
  'lib/features/workspace/presentation/screens/workspace_settings_reports.dart': (
    2,
    "a document: the configuration report prints its generation date",
  ),
  'lib/features/workspace/presentation/widgets/badge_manager/badge_sheet_pdf.dart': (
    1,
    "a document: the badge sheet's cover prints its issue date",
  ),
  'lib/features/workspace/presentation/widgets/bi_customer_views.dart': (
    2,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/bi_dashboard_content.dart': (
    // the fourth is the Monday that labels a week on the axis
    4,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/bi_export.dart': (
    2,
    "a document: the analytics export's issue date prints in the document's locale",
  ),
  'lib/features/workspace/presentation/widgets/bi_module_section.dart': (
    3,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/bi_session_views.dart': (
    // the names of the weekdays and of the hours the classes are cut into
    2,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/bi_overview_views.dart': (
    1,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/bi_toolbar.dart': (
    // the second gives the first and last day of a week beside its number
    2,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/bi_vendor_views.dart': (
    2,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/capacity_evidence.dart': (
    2,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/capacity_kpi_card.dart': (
    5,
    "BI renderers shared by the screens and the printed export: they format in the locale they are handed, and every screen hands them the member's format locale (appFormatOf(context).locale)",
  ),
  'lib/features/workspace/presentation/widgets/holiday_import_sheet.dart': (
    1,
    "a machine key: the ISO day a holiday is matched by, never shown",
  ),
  'lib/features/workspace/presentation/widgets/note_record_choices.dart': (
    4,
    "a baked label: the reference a note carries is written in the note's language, stored as text",
  ),
  'lib/features/workspace/presentation/workspace_data_report_strings.dart': (
    4,
    "a document: the workspace data report prints in the document's locale",
  ),
};

/// The ceilings: 0 since #3484's sweeps (recorded before them: DateFormat. 141,
/// NumberFormat. 31, moneyFormat( 93, .toLocal() 42, WorkspaceTime.display 8).
const _ceilings = <String, int>{
  'DateFormat.': 0,
  'NumberFormat.': 0,
  'moneyFormat(': 0,
  '.toLocal()': 0,
  'WorkspaceTime.display': 0,
};

/// #4427 -- `MaterialLocalizations.format*Date(` left in presentation.
const _materialDateCeiling = 0;

final _kinds = [
  LiteralKind('DateFormat.', RegExp(r'\bDateFormat\.')),
  LiteralKind('NumberFormat.', RegExp(r'\bNumberFormat\.')),
  LiteralKind('moneyFormat(', RegExp(r'\bmoneyFormat\(')),
  LiteralKind('.toLocal()', RegExp(r'\.toLocal\(\)')),
  LiteralKind('WorkspaceTime.display', RegExp(r'\bWorkspaceTime\.display\b')),
];

/// The files of [sources] (path to source) in which the platform writes an hour of the day.
Set<String> _platformTimes(Map<String, String> sources) => {
  for (final MapEntry(key: path, value: source) in sources.entries)
    if (_platformTime.hasMatch(source)) path,
};

/// The words the schedule board has by itself, for an app that gives it none: DesKilo's boards write every hour with
/// `AppBoardWords.time`, which goes through `AppFormat`.
const _boardWords = 'packages/schedule_board/lib/src/words.dart';

final _platformTime = RegExp(r'\bformatTimeOfDay\b|\.format\(\s*context\s*\)');

void main() {
  final presentation = filesUnder(['lib/features']).where(
    (f) =>
        f.path.contains('/presentation/') &&
        !f.path.endsWith('.g.dart') &&
        !f.path.endsWith('.freezed.dart') &&
        !_allowed.containsKey(f.path),
  );

  test('every allowed file exists, says why and holds its pinned count', () {
    for (final MapEntry(key: path, value: (pinned, why)) in _allowed.entries) {
      expect(File(path).existsSync(), isTrue, reason: '$path is gone: drop it');
      expect(why.trim(), isNotEmpty, reason: path);
      final counted = countLiterals([File(path)], _kinds);
      final n = counted.values.fold(0, (s, perFile) => s + total(perFile));
      expect(n, pinned,
          reason: '$path: $n raw format calls, pinned at $pinned. A new one '
              'goes through AppFormat; a removed one lowers the pin.');
    }
  });

  // #4427 -- a date in a screen follows the member's format locale
  // (AppFormat.dates), not the interface language MaterialLocalizations
  // formats in. Recorded at 43 on b4e4bde00; 0 since the sweep.
  test('MaterialLocalizations date formats in presentation only fall', () {
    final kind = LiteralKind(
      'format*Date(',
      RegExp(r'\.format((Compact|Medium|Full|Short)Date|MonthYear|ShortMonthDay)\b'),
    );
    final perFile = countLiterals(presentation, [kind])[kind.name]!;
    expect(
      total(perFile),
      lessThanOrEqualTo(_materialDateCeiling),
      reason: ratchetMessage(
        rule: 'dates (#4427): use AppFormat.dates(DateShape.x) or AppFormat.date',
        kind: kind.name,
        ceiling: _materialDateCeiling,
        actual: total(perFile),
        perFile: perFile,
      ),
    );
    final stock = {
      for (final e in perFile.entries)
        if (e.key.startsWith('lib/features/stock/')) e.key: e.value,
    };
    expect(stock, isEmpty, reason: 'stock formats every date through AppFormat');
  });

  test('no hour of the day is written by the platform', () {
    expect(_platformTimes({'a.dart': 'MaterialLocalizations.of(context).formatTimeOfDay(at)', 'b.dart': 'material\n    .formatTimeOfDay', 'c.dart': 'editor.at?.format(context)', 'd.dart': 'at\n  .format( context )', 'e.dart': 'format.timeOfDay(minute)', 'f.dart': 'dates.format(day)'}), {'a.dart', 'b.dart', 'c.dart', 'd.dart'});
    final sources = {for (final f in appAndPackageFiles()) f.path.replaceAll(r'\', '/'): f.readAsStringSync()};
    expect(sources, isNotEmpty);
    expect(sources['lib/core/ui/board/board_words.dart'], contains('String time(int minute) => format.'), reason: 'the app has its own words for the board');
    expect(_platformTimes(sources), {_boardWords}, reason: 'write it with AppFormat.timeOfDay(minutes), or AppFormat.time(instant): appFormatOf(context), on a personal page personalFormatOf(context)');
  });

  test('presentation never formats a time with DateFormat.Hm or .jm', () {
    final counted = countLiterals(presentation, [
      LiteralKind('Hm/jm', RegExp(r'DateFormat\.(Hm|jm)\(')),
    ])['Hm/jm']!;
    expect(total(counted), 0,
        reason: 'use AppFormat.time() — ref.watch(appFormatProvider) or '
            'appFormatOf(context):\n${counted.keys.join('\n')}');
  });

  final counted = countLiterals(presentation, _kinds);
  for (final kind in _kinds) {
    test('raw "${kind.name}" calls in presentation only fall', () {
      final perFile = counted[kind.name]!;
      final ceiling = _ceilings[kind.name]!;
      expect(
        total(perFile),
        ceiling,
        reason: ratchetMessage(
          rule: 'format seam (#3484): format through AppFormat '
              '(ref.watch(appFormatProvider) or appFormatOf(context))',
          kind: kind.name,
          ceiling: ceiling,
          actual: total(perFile),
          perFile: perFile,
        ),
      );
    });
  }

  // #4322 -- the seam did not look below presentation, where the device's zone still decided what a
  // person saw (the year of an invoice, a credit's printed date). A model factory keeps an instant
  // as an instant; the zone is chosen where the value is shown or printed (AppFormat) or where a
  // calendar date is read (`businessDateOf`, `WorkspaceCalendar.dateOf`). The `.toLocal()` calls
  // left below presentation are pinned with their reason, and the count only falls.
  const belowPresentation = <String, (int, String)>{
    'lib/features/money/domain/company_lookup.dart': (
      1,
      'an instant stamp (lookedUpAt): shown through AppFormat, read by no calendar rule',
    ),
    'lib/features/money/domain/einvoice_gateway.dart': (
      2,
      'transmission stamps (sentAt, receiptAt): shown through AppFormat, read by no calendar rule',
    ),
    'lib/features/money/domain/vies_check.dart': (
      1,
      'an instant stamp (checkedAt): shown through AppFormat, read by no calendar rule',
    ),
    'lib/features/profile/domain/rights_request.dart': (
      1,
      'an instant stamp (receivedAt): shown through AppFormat, read by no calendar rule',
    ),
    // #3634: my_reservations_composition.dart's 2 left with the host composition to lib/core/data/host_composition.dart
    // (outside this scan): the same documented fallback to the device's zone for a row whose business names none.
    'lib/features/workspace/providers/business_date_provider.dart': (
      1,
      "the documented fallback to the device's day while the workspace has no calendar yet",
    ),
  };

  test('.toLocal() below presentation is pinned with its reason and only falls (#4322)', () {
    final below = filesUnder(['lib/features', ...packageLibRoots()]).where(
      (f) =>
          (f.path.startsWith('packages/') ||
              f.path.contains('/domain/') ||
              f.path.contains('/data/') ||
              f.path.contains('/application/') ||
              f.path.contains('/providers/')) &&
          !f.path.endsWith('.g.dart') &&
          !f.path.endsWith('.freezed.dart'),
    );
    final toLocal = RegExp(r'\.toLocal\(\)');
    final seen = <String, int>{};
    for (final f in below) {
      final n = codeLines(f).where(toLocal.hasMatch).length;
      if (n > 0) seen[f.path] = n;
    }
    final expected = {for (final e in belowPresentation.entries) e.key: e.value.$1};
    expect(seen, expected,
        reason: 'a new `.toLocal()` below presentation reads the DEVICE zone: keep the instant, and '
            "choose the zone where it is shown (AppFormat) or read its date on the business's "
            'calendar (businessDateOf). A removed one lowers the pin.');
    for (final MapEntry(key: path, value: (_, why)) in belowPresentation.entries) {
      expect(why.trim(), isNotEmpty, reason: path);
    }
  });

  // A paper, an e-invoice and an export name the day of the business: the reader of an invoice is given the clock of the
  // business that issued it, and a package that writes a document has no zone of its own to turn a moment by.
  test('no package that holds an invoice or writes a document reads the zone of the device', () {
    final writes = RegExp(
      r'^packages/deskilo_(invoice_model|accounting_interchange|money_kernel|vat_declaration|tax_reference|xlsx|document_\w+|jurisdiction_\w+)/lib/',
    );
    final files = filesUnder(['packages']).where((f) => writes.hasMatch(f.path)).toList();
    for (final package in ['deskilo_invoice_model', 'deskilo_accounting_interchange', 'deskilo_document_pdf', 'deskilo_jurisdiction_es']) {
      expect(files.where((f) => f.path.startsWith('packages/$package/')), isNotEmpty, reason: '$package is read');
    }
    final toLocal = RegExp(r'\.toLocal\(\)');
    expect(
      [
        for (final f in files)
          if (codeLines(f).any(toLocal.hasMatch)) f.path,
      ],
      isEmpty,
      reason: "`.toLocal()` makes the day of a document the device's: take the clock of the business from the caller, as "
          '`Invoice.fromRow` does',
    );
  });

  test('the constructor forms DateFormat( and NumberFormat( in presentation and packages only fall (#4322)', () {
    final ctor = RegExp(r'\b(DateFormat|NumberFormat)\(');
    final all = filesUnder(['lib/features', ...packageLibRoots()]).where(
      (f) => (f.path.startsWith('packages/') || f.path.contains('/presentation/')) && !f.path.endsWith('.g.dart') && !f.path.endsWith('.freezed.dart'),
    );
    final perFile = <String, int>{};
    for (final f in all) {
      final n = codeLines(f).where(ctor.hasMatch).length;
      if (n > 0) perFile[f.path] = n;
    }
    expect(
      perFile.values.fold(0, (a, b) => a + b),
      _constructorFormsCeiling,
      reason: 'a raw DateFormat( or NumberFormat( knows the member\'s locale and zone only if it goes '
          'through AppFormat; the count only falls:\n${perFile.entries.map((e) => '${e.key}: ${e.value}').join('\n')}',
    );
  });
}

/// The raw constructor forms left in presentation (#4322): the named ones are at 0 since #3484.
const _constructorFormsCeiling = 5;
