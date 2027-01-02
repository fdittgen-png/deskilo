// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3653 — what a person reads is formatted by the boundary
// (`lib/core/i18n/app_format.dart`, `rate_format.dart`, `capitalize.dart`),
// never by hand: a rate as "8.1 %" built with a dot decimal and a literal
// sign, a raw ISO day in a Text, a forced 24-hour clock, a capital taken from
// the first code unit. `format_seam_test.dart` guards the Intl entry points;
// this one guards the hand-built text around them, in every layer.
//
// The writers of a MACHINE-READABLE format (the accountant CSV, DATEV, FEC,
// SAF-T, e-invoices, VAT files) and the stored keys are not displays: they
// keep their canonical formatters and are named below with the invariant
// each implements. No ambient format is ever passed into an export writer.
//
// Each kind is counted per file; a file's count is pinned and only falls.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'literal_ratchet.dart';

/// A pinned count and the invariant that justifies it.
typedef Allowed = (int, String);

const _machineMoney =
    'a machine file: the point-decimal, locale-independent money/tax text of '
    'a versioned export, identical whoever clicks Export';

const _englishPaper =
    'the English words a paper falls back to where its caller hands it none; the app hands it the words and the '
    'formats of its language';

const _formName =
    'the name of a line in the catalogue of a VAT return without a form of its own, in the English every country '
    'without one gets';

/// Every file that may hold a kind, with its pinned count.
const _allowed = <String, Map<String, Allowed>>{
  'toStringAsFixed(': {
    'lib/core/theme/contrast_audit.dart': (
      1,
      'a developer audit message naming a contrast ratio, never shown to a member',
    ),
    'lib/features/money/domain/purchase_match.dart': (
      2,
      'a purchase order quantity the server sent as a JSON number, brought to the six-decimal text of the ledger scale (orderQuantityOf, #4393, #4963), read by the exact parser, not a display',
    ),
    'lib/core/format/cents.dart': (
      1,
      'the point-decimal text of an amount typed into a field (`centsToMajor`), read back by the input parser, not a display',
    ),
    'lib/features/money/domain/accountant_csv.dart': (2, _machineMoney),
    'lib/features/money/domain/vat_register_it.dart': (
      1,
      'a machine file: the Italian VAT register states the rate with two decimals',
    ),
    'lib/features/money/domain/report_layout/pdf_geometry.dart': (
      2,
      'a coordinate in millimetres in a developer trace, not a value a member reads',
    ),
    'lib/features/directory/presentation/public_page_place.dart': (
      2,
      'a machine key: a latitude and a longitude in a map link',
    ),
    'lib/features/money/presentation/widgets/price_negotiation_sheet.dart': (
      1,
      'the text of a discount input field, not a display',
    ),
    'lib/features/reservations/presentation/widgets/place_feedback_bar.dart': (
      2,
      'a star average with one decimal; a rating is not a rate or an amount',
    ),
    'packages/deskilo_accounting_interchange/lib/src/saf_t_writer.dart': (1, _machineMoney),
    'packages/deskilo_invoice_model/lib/src/vat_rate.dart': (
      1,
      'the plain text of a rate too small or too large for toString, read back by the exact parser, not a display',
    ),
    'packages/deskilo_invoice_model/lib/src/report_strings.dart': (2, _englishPaper),
    'packages/deskilo_jurisdiction_ch/lib/src/ech0217_writer.dart': (
      1,
      'a machine file: the Swiss VAT return (eCH-0217) states the rate with two decimals',
    ),
    'packages/deskilo_jurisdiction_es/lib/src/vat_register_es_sii.dart': (
      1,
      'a machine file: the Spanish VAT register (SII) states the rate with two decimals',
    ),
    'packages/deskilo_jurisdiction_es/lib/src/verifactu_xml.dart': (
      1,
      'a machine file: VERI*FACTU states the rate with two decimals',
    ),
    'packages/deskilo_jurisdiction_it/lib/src/it_registers.dart': (
      1,
      'a machine file: the Italian register of the takings states the rate with two decimals',
    ),
    'packages/deskilo_jurisdiction_it/lib/src/fatturapa_text.dart': (
      1,
      'a machine file: the RateType of the FatturaPA has two decimals',
    ),
    'packages/deskilo_money_kernel/lib/src/number_text.dart': (
      2,
      'the canonical text of a rate that the machine files share (`percentText`); a screen has AppFormat.ratePercent',
    ),
    'packages/deskilo_vat_declaration/lib/src/vat_form_catalogue.dart': (1, _formName),
    'packages/deskilo_xlsx/lib/src/xlsx.dart': (
      2,
      'a machine file: the number of a cell and the width of its column; Excel shows it in the format of its reader',
    ),
  },
  'a rate built with a literal %': {
    'lib/core/documents/deposit_wording.dart': (
      6,
      'the share on the Demo\'s deposit line and the rate of a part paid in advance in five languages, in the words the '
      'server writes on the document (quote_deposit_subject, deposit_rate_label)',
    ),
    'lib/features/money/domain/accountant_csv.dart': (2, _machineMoney),
    // the body of the invoice left report_letter_layouts.dart for this file, with its tables
    'lib/features/money/domain/report_letter_invoice_body.dart': (
      14,
      'layout geometry: column widths in percent units of a stored layout file, not a displayed rate',
    ),
    'lib/features/money/domain/report_letter_layouts.dart': (
      24,
      'layout geometry: column widths in percent units of a stored layout file, not a displayed rate',
    ),
    'lib/features/money/domain/report_till_layouts.dart': (
      4,
      'layout geometry: column widths in percent units of a stored layout file, not a displayed rate',
    ),
    'lib/features/money/presentation/report_sample_data.dart': (
      6,
      'a sample row printed to show a design its placeholders: fixed French sample data, never a member\'s figure',
    ),
    'lib/features/money/domain/xero_invoice_csv.dart': (
      2,
      'a machine file: the Xero import label, point-decimal',
    ),
    'lib/features/money/presentation/report_defaults_letters.dart': (
      1,
      'a template: the Jinja-style `{% if %}` blocks of a stored report design, not a rate',
    ),
    'lib/features/money/domain/report_layout_file.dart': (
      1,
      'a machine file: the layout file\'s unit vocabulary',
    ),
    'lib/features/directory/data/supabase_public_discovery_repository.dart': (
      1,
      'a machine key: the SQL LIKE wildcard of a search',
    ),
    'packages/deskilo_accounting_interchange/lib/src/saf_t_writer.dart': (1, _machineMoney),
    'packages/deskilo_accounting_interchange/lib/src/fec_writer.dart': (
      1,
      'a machine file: the label of a line of the FEC, in the French of a French journal',
    ),
    'packages/deskilo_document_model/lib/layout_units.dart': (
      1,
      'a machine file: the unit of a length in a stored layout',
    ),
    'packages/deskilo_invoice_model/lib/src/report_strings.dart': (1, _englishPaper),
    'packages/deskilo_vat_declaration/lib/src/vat_form_catalogue.dart': (1, _formName),
    'packages/deskilo_xlsx/lib/src/xlsx_number.dart': (
      1,
      'the text of a cell somebody filled in, handed to the importer that reads it, not a display',
    ),
  },
  'a raw ISO day in displayed text': {},
  'a forced 24-hour clock': {
    'lib/features/profile/presentation/screens/developer_screen.dart': (
      3,
      'machine stamps: file names and the raw developer log line, never a member-facing time',
    ),
  },
  'a clock by the locale convention': {
    'lib/core/i18n/reference_when.dart': (
      1,
      'a label baked into a message for OTHER readers (`referenceWhen` without a reader): the reference language\'s own convention, never the sender\'s clock preference, so every participant reads the same line',
    ),
  },
  'a capital from the first code unit': {
    'lib/features/workspace/domain/workspace_export_labels.dart': (
      1,
      'a stored key in readable English (`created_at` is `Created at`), not a localized value',
    ),
    'lib/features/workspace/domain/workspace_process.dart': (
      2,
      'a catalogue key built into an ARB key name (`processFoo`), ASCII by construction',
    ),
    'lib/features/workspace/domain/setup_obligations.dart': (
      1,
      'the English source sentence of an obligation, not a localized value',
    ),
  },
};

final _kinds = <LiteralKind>[
  LiteralKind('toStringAsFixed(', RegExp(r'\.toStringAsFixed\(')),
  LiteralKind(
    'a rate built with a literal %',
    RegExp(r'''(?:\}|\$\w+)\s?%(?=['"\s)])|['"]\d+(?:[.,]\d+)?\s?%['"]'''),
  ),
  LiteralKind(
    'a raw ISO day in displayed text',
    RegExp(
      r'(?:\bText\(|\bl10n\.\w+\()(?:(?!;)[\s\S])*?(?:(?<![.\w])isoDay\(|toIso8601String\()',
    ),
  ),
  LiteralKind(
    'a forced 24-hour clock',
    RegExp(r'''\.add_Hm\(\)|DateFormat\.Hm\(|DateFormat\(\s*['"][^'"]*HH'''),
  ),
  LiteralKind(
    'a clock by the locale convention',
    RegExp(r'\.add_jms?\(\)|DateFormat\.jms?\('),
  ),
  LiteralKind(
    'a capital from the first code unit',
    RegExp(r'\[0\]\.toUpperCase\(\)|substring\(0,\s?1\)\.toUpperCase\(\)'),
  ),
];

/// The boundary itself: the one place allowed to build these.
const _boundary = {
  'lib/core/i18n/app_format.dart',
  'lib/core/i18n/rate_format.dart',
  'lib/core/i18n/capitalize.dart',
};

void main() {
  group('the patterns see what they name, and only that', () {
    bool hits(String kind, String code) =>
        _kinds.firstWhere((k) => k.name == kind).pattern.hasMatch(code);

    test('a rate built by hand', () {
      expect(hits('a rate built with a literal %', r"'${p.rate} %'"), isTrue);
      expect(hits('a rate built with a literal %', r"'$pct %'"), isTrue);
      expect(hits('a rate built with a literal %', "'20 %'"), isTrue);
      expect(
        hits('a rate built with a literal %', 'final r = (a + b) % 7;'),
        isFalse,
      );
      expect(
        hits('a rate built with a literal %', r"format.ratePercent(8.1)"),
        isFalse,
      );
    });

    test('a raw ISO day in a Text or a message', () {
      expect(
        hits('a raw ISO day in displayed text', 'Text(isoDay(day))'),
        isTrue,
      );
      expect(
        hits(
          'a raw ISO day in displayed text',
          'l10n.since(\n  day.toIso8601String())',
        ),
        isTrue,
      );
      expect(
        hits(
          'a raw ISO day in displayed text',
          'Text(appFormatOf(context).isoDay(day))',
        ),
        isFalse,
      );
      expect(
        hits('a raw ISO day in displayed text', 'final key = isoDay(day);'),
        isFalse,
      );
    });

    test('a forced 24-hour clock and a first-code-unit capital', () {
      expect(
        hits('a forced 24-hour clock', 'DateFormat.yMd().add_Hm()'),
        isTrue,
      );
      expect(hits('a forced 24-hour clock', "DateFormat('HH:mm')"), isTrue);
      expect(
        hits('a forced 24-hour clock', 'DateFormat.yMd().add_jm()'),
        isFalse,
      );
      // #3819 — the locale's own clock ignores the person's preference.
      expect(
        hits('a clock by the locale convention', 'DateFormat.MMMd(l).add_jm()'),
        isTrue,
      );
      expect(hits('a clock by the locale convention', 'DateFormat.jm(l)'), isTrue);
      expect(
        hits('a clock by the locale convention', 'format.wallTime(at)'),
        isFalse,
      );
      expect(
        hits(
          'a capital from the first code unit',
          'name[0].toUpperCase() + name.substring(1)',
        ),
        isTrue,
      );
      expect(
        hits(
          'a capital from the first code unit',
          'capitalizeFirst(name, locale: l)',
        ),
        isFalse,
      );
    });
  });

  final files = [
    for (final f in appAndPackageFiles())
      if (!_boundary.contains(f.path.replaceAll(r'\', '/'))) File(f.path),
  ];
  final counted = countLiterals(files, _kinds);

  for (final kind in _kinds) {
    test('${kind.name}: only where it is allowed, each count pinned', () {
      final allowed = _allowed[kind.name] ?? const <String, Allowed>{};
      final perFile = counted[kind.name]!;
      final problems = <String>[];
      for (final MapEntry(key: path, value: n) in perFile.entries) {
        final key = path.replaceAll(r'\', '/');
        final pinned = allowed[key]?.$1 ?? 0;
        if (n != pinned) {
          problems.add(
            '$key: $n, pinned at $pinned. A new one goes through the '
            'boundary (AppFormat.ratePercent / fractionPercent / isoDay / '
            'calendarDay / time / wallTime, capitalizeFirst); a removed one lowers '
            'the pin.',
          );
        }
      }
      for (final MapEntry(key: path, value: (pinned, why)) in allowed.entries) {
        expect(why.trim(), isNotEmpty, reason: path);
        expect(
          File(path).existsSync(),
          isTrue,
          reason: '$path is gone: drop it',
        );
        if (!perFile.containsKey(path) && pinned > 0) {
          problems.add('$path: 0, pinned at $pinned: drop it from the list.');
        }
      }
      expect(
        problems,
        isEmpty,
        reason:
            'format boundary (#3653), "${kind.name}":\n'
            '${problems.join('\n')}',
      );
    });
  }
}
