// SPDX-License-Identifier: AGPL-3.0-or-later
// Custom and positioned reports retain mandatory limitations in previews and PDFs.
import 'dart:io';

import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/bank/reconciliation_report.dart';
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/presentation/bank_reconciliation_words.dart';
import 'package:deskilo/features/money/presentation/document_pictures.dart';
import 'package:deskilo/features/money/presentation/letter_doc_pdf.dart';
import 'package:deskilo/features/money/presentation/printed_design.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final l10n = AppLocalizationsEn();
  final words = bankReconciliationWordsOf(l10n, names: const {});
  final report = BankReconciliationReport(
    statement: StoredBankStatement(
      id: 'statement',
      format: BankFileFormat.camt053,
      account: 'account',
      currency: 'EUR',
      from: DateTime.utc(2026),
      to: DateTime.utc(2026),
      lineCount: 0,
      openCount: 0,
    ),
    lines: const [],
    sourceUnavailableOrInaccessible: true,
    sourceAssociationUnavailable: true,
    unmappedSourceCount: 2,
  );
  final notices = bankReconciliationNotices(words, report);
  final data = <String, Object?>{
    'workspace': 'Test',
    'book_period': 'January',
    'book_rows': const [],
  };
  final designs = <String, ReportBands>{
    'default': defaultBandsForDoc('bank_reconciliation', l10n),
    'custom': const ReportBands(body: 'Custom statement difference: zero'),
  };
  for (final entry in designs.entries) {
    test('${entry.key} preview retains mandatory and conditional notices', () {
      final result = withBankReconciliationNotices(
        renderReportBands(bands: entry.value, data: data)!,
        notices,
      );
      final text = result.body.whereType<ReportText>().map((b) => b.text);
      expect(text, containsAll(notices));
      expect(
        notices,
        containsAll([
          l10n.bankReconCoverage,
          l10n.bankReconSeparateReads,
          l10n.bankReconBooksUnavailable,
          l10n.bankReconOriginalUnavailable,
          '${l10n.bankReconUnmappedCount}: 2',
        ]),
      );
    });
  }

  test('unavailable source reason survives a custom design', () {
    final unavailable = BankReconciliationReport(
      statement: report.statement,
      lines: const [],
      sourceIssue: BankSourceIssue.readUnavailable,
    );
    // Movements of the file that could not be counted are said without a number.
    final uncounted = BankReconciliationReport(statement: report.statement, lines: const [], sourceAssociationUnavailable: true);
    expect(bankReconciliationNotices(words, uncounted), contains(l10n.bankReconSourceUnassociated));
    final result = withBankReconciliationNotices(
      renderReportBands(bands: designs['custom']!, data: data)!,
      bankReconciliationNotices(words, unavailable),
    );
    expect(
      result.body.whereType<ReportText>().map((b) => b.text),
      contains(l10n.bankReconReadUnavailable),
    );
  });

  testWidgets('band and positioned PDF retain a separate notice body', (
    tester,
  ) async {
    WidgetRef? captured;
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Consumer(
            builder: (context, ref, _) {
              captured = ref;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final banded = renderReportBands(bands: designs['custom']!, data: data)!;
    const positioned =
        '<report-layout page="A4"><body>'
        '<text>Positioned custom statement difference: zero</text>'
        '</body></report-layout>';
    for (final name in ['default', 'custom', 'positioned']) {
      final rendered = name == 'default'
          ? renderReportBands(bands: designs[name]!, data: data)!
          : banded;
      final result = await tester.runAsync(
        () => letterPdfOf(
          DocumentPictures(captured!),
          (
            report: rendered,
            title: name,
            layoutXml: name == 'positioned'
                ? LayoutDesign(positioned, own: false, onBands: BandDesign(designs['custom']!, own: true, shipped: designs['default']!))
                : null,
            data: data,
            images: const {},
          ),
          kind: 'bank_reconciliation',
          pageLabel: 'Page',
          mandatoryNotices: notices,
        ),
      );
      expect(result!.bytes, isNotEmpty);
      final output = Platform.environment['BANK_NOTICE_PDF_DIR'];
      if (output != null) {
        final file = File('$output/$name.pdf')..writeAsBytesSync(result.bytes);
        final extracted = Process.runSync('pdftotext', [
          '-layout',
          file.path,
          '-',
        ]);
        expect(extracted.exitCode, 0, reason: '${extracted.stderr}');
        final text = '${extracted.stdout}'.replaceAll(RegExp(r'\s+'), ' ');
        for (final notice in notices) {
          expect(text, contains(notice));
        }
        if (name == 'positioned') {
          expect(
            text,
            contains('Positioned custom statement difference: zero'),
          );
        }
      }
    }
  });

  /// A movement of [cents] of 3 March 2026 that stands at [status].
  StoredBankLine line(String id, int cents, BankLineStatus status) => StoredBankLine(
    id: id,
    position: 1,
    bookingDate: DateTime.utc(2026, 3, 3),
    valueDate: DateTime.utc(2026, 3, 3),
    amountCents: cents,
    currency: 'EUR',
    status: status,
    counterpartyName: id,
  );

  test('six movements stand under where they ended, each list with its total, and every reservation once', () {
    final six = BankReconciliationReport(
      statement: StoredBankStatement(
        id: 'six',
        format: BankFileFormat.camt053,
        account: 'account',
        currency: 'EUR',
        from: DateTime.utc(2026, 3),
        to: DateTime.utc(2026, 3, 31),
        lineCount: 6,
        openCount: 2,
        closingCents: 7700,
      ),
      lines: [
        line('a', 5000, BankLineStatus.matched),
        line('b', -1000, BankLineStatus.reconciled),
        line('c', 300, BankLineStatus.setAside),
        line('d', 2000, BankLineStatus.matched),
        line('e', 900, BankLineStatus.open),
        line('f', -500, BankLineStatus.review),
      ],
      sourceUnavailableOrInaccessible: true,
      sourceIssue: BankSourceIssue.readUnavailable,
      sourceAssociationUnavailable: true,
      unmappedSourceCount: 2,
    );
    final rows = bankReconciliationReportData(
      six,
      words: words,
      money: (cents, currency) => '$cents',
      date: (day) => '${day.day}.${day.month}.',
    )['book_rows']! as List<Map<String, Object?>>;
    // The answers on top are those of the page, with the opening balance named as worked out.
    expect(rows.map((r) => r['label']), containsAllInOrder([
      'Opening 1000 + movements 6700 = closing 7700 · It adds up',
      l10n.bankCheckWorkedOut,
      l10n.bankCheckFirst,
      '4 of 6 explained',
      'Matched (3)',
      'Set aside (1)',
      'Open (2)',
    ]));
    expect([for (final r in rows) if (r['strong'] == true) r['balance']], ['6000', '300', '400']);
    expect([for (final r in rows) if (r['label'] == '3.3.') r['balance']], ['5000', '-1000', '2000', '300', '900', '-500']);
    // Nothing waits for a clarification yet: no empty list says so.
    expect(rows.where((r) => '${r['label']}'.contains('clarify')), isEmpty);
    final printed = withBankReconciliationNotices(
      renderReportBands(bands: designs['default']!, data: {...data, 'book_rows': rows})!,
      bankReconciliationNotices(words, six),
    );
    final texts = [
      for (final b in printed.body)
        if (b is ReportText) b.text else if (b is ReportTableRow) ...b.cells,
    ];
    final notices = bankReconciliationNotices(words, six);
    expect(notices.toSet(), hasLength(notices.length));
    for (final notice in notices) {
      expect(texts.where((t) => t.contains(notice)), hasLength(1), reason: notice);
    }
    // One absent original is one reservation; no payout arrived, so nothing is said about a provider's money.
    expect(notices, isNot(contains(l10n.bankReconOriginalUnavailable)));
    expect(notices, isNot(contains(l10n.bankReconClearingUnavailable)));
  });
}
