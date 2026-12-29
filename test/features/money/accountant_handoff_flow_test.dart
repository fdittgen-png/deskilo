// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1640 — the accountant CSV through the real app: the preflight shows
// before anything is saved, Save writes the file and its report, and a
// document that changes while the owner reviews stops the save.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/book_period_repository.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/features/money/domain/accountant_handoff.dart';
import 'package:deskilo/features/money/providers/book_period_providers.dart';
import 'package:deskilo/features/money/providers/book_profile_providers.dart';
import 'package:deskilo/features/money/providers/period_check_providers.dart';
import 'package:deskilo/features/money/providers/till_sales_left_out_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/navigation.dart';
import 'period_check_answers.dart';

Future<
  ({DemoMoney money, List<({String name, Uint8List bytes})> saved})
>
_openPreflight(
  WidgetTester tester, {
  bool failSave = false,
  Future<void> Function(DemoMoney money)? prepare,
  // the list of matches answers as the server's does, without the amounts it does not select
  bool plainList = false,
  // a business that keeps a book: the reader behind its check, and where its files are recorded
  ({ScriptedPeriodCheck check, FakeBookPeriodRepository log})? book,
  // what the documents leave out of the till's sales; null as the Demo answers
  TillSalesLeftOutReader? till,
}) async {
  final money = plainList ? _PlainListMoney() : DemoMoney();
  final workspace = book == null
      ? null
      : (FakeWorkspaceRepository.withWorkspace(
          featureFlags: const {'accountingBook': true},
        )..sites.add(
          const Site(
            id: 's1',
            workspaceId: 'ws-1',
            name: 'Atelier',
            isDefault: true,
          ),
        ));
  await money.invoiceCommands.createInvoice(
    workspaceId: 'ws-1',
    memberId: 'member-1',
    period: '2026-06',
  );
  await money.invoiceCommands.createInvoice(
    workspaceId: 'ws-1',
    memberId: 'member-1',
    period: '2026-07',
  );
  await prepare?.call(money);
  final saved = <({String name, Uint8List bytes})>[];
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        if (till != null) ...[
          tillSalesLeftOutReaderProvider.overrideWithValue(till),
          // the books hold every sale of the till: only the documents leave them out
          tillSalesNotInBooksReaderProvider.overrideWithValue(const _TillInTheBooks()),
        ],
        if (book != null) ...[
          periodCheckReaderProvider.overrideWithValue(book.check),
          bookPeriodRepositoryProvider.overrideWithValue(book.log),
          bookProfileRepositoryProvider.overrideWithValue(
            FakeBookProfileRepository(),
          ),
        ],
        typedFileSaverProvider.overrideWithValue(({
          required bytes,
          required fileName,
        }) async {
          if (failSave) throw Exception('disk full');
          saved.add((name: fileName, bytes: bytes));
          return SavedFile('Download/$fileName');
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('My finances'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('money-face-invoices')));
  await tester.pumpAndSettle();
  await openMoneyWorkspaceTools(tester);
  await tester.ensureVisible(find.byKey(const ValueKey('invoices-button')));
  await tester.tap(find.byKey(const ValueKey('invoices-button')));
  await tester.pumpAndSettle();
  await tapInvoicingTool(tester, 'invoice-register-button');
  await tester.tap(find.byKey(const ValueKey('invoice-accounting-export')));
  await tester.pumpAndSettle();
  final option = find.byKey(const ValueKey('accounting-export-accountant_csv'));
  await tester.ensureVisible(option);
  await tester.tap(option);
  await tester.pumpAndSettle();
  return (money: money, saved: saved);
}

/// The list of matches as the server gives it: without the amount given up, the credit kept and the refunds, which
/// only the accounting source holds.
class _PlainMatchList extends DemoInvoiceQueries {
  _PlainMatchList(super._m);

  @override
  Future<Map<String, InvoiceMatch>> fetchInvoiceMatches(
    String workspaceId,
  ) async => {
    for (final MapEntry(key: id, value: match)
        in (await super.fetchInvoiceMatches(workspaceId)).entries)
      id: match.copyWith(
        writeoffCents: null,
        keptCreditCents: 0,
        refunds: const [],
      ),
  };
}

/// The Demo's money whose list of matches is the plain one.
class _PlainListMoney extends DemoMoney {
  late final _plain = _PlainMatchList(this);

  @override
  DemoInvoiceQueries get invoiceQueries => _plain;
}

/// A till that sold 40 times in the year; the documents hold none of it.
class _Till implements TillSalesLeftOutReader {
  /// Every period that was asked for.
  final asked = <TillSalesPeriod>[];

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async {
    asked.add(period);
    return [(currency: 'EUR', sales: 40, salesMinor: 12345, corrections: 0, correctionsMinor: 0)];
  }
}

/// The count of the sales the books do not hold, for books that hold them all.
class _TillInTheBooks implements TillSalesLeftOutReader {
  const _TillInTheBooks();

  @override
  Future<List<TillSalesLeftOut>> read(TillSalesPeriod period) async => const [];
}

/// Pays the first invoice in part from a kept credit and gives up the rest.
Future<void> _writeOffTheRest(DemoMoney money) async {
  final invoice = money.invoices.first;
  money.invoiceMatchesStore[invoice.id] = InvoiceMatch(
    invoiceId: invoice.id,
    paidCents: invoice.totalCents - 100,
    keptCreditCents: 200,
    writeoffAt: invoice.issuedAt,
    writeoffCents: 100,
    resolution: MatchResolution.underAccepted.wire,
    matchedAt: invoice.issuedAt,
  );
}

void main() {
  testWidgets('a write-off and a kept credit that did not change let the export be saved', (tester) async {
    final r = await _openPreflight(
      tester,
      prepare: _writeOffTheRest,
      plainList: true,
    );
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('The invoices changed while you were reviewing'),
      findsNothing,
    );
    expect(r.saved, hasLength(1));
  });

  test('another receipt of a payment gives the reviewed books another fingerprint', () {
    String digest(int day) => accountantScopeDigest(
      const [],
      {
        'a': InvoiceMatch(
          invoiceId: 'a',
          paidCents: 100,
          resolution: MatchResolution.exact.wire,
          matchedAt: DateTime(2026, 6, 5),
          receipts: [
            InvoiceReceipt(invoiceId: 'a', day: DateTime(2026, 6, day), cents: 100),
          ],
        ),
      },
      const {'a'},
    );
    expect(digest(5), digest(5));
    expect(digest(5), isNot(digest(6)));
  });

  testWidgets('the preflight comes first; Save writes the file and its '
      'report', (tester) async {
    final r = await _openPreflight(tester);
    expect(find.byKey(const ValueKey('handoff-preflight')), findsOneWidget);
    expect(r.saved, isEmpty, reason: 'nothing is saved before Save');
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    await tester.pumpAndSettle();
    expect(
      r.saved.single.name,
      endsWith('.zip'),
      reason: 'the file and its report travel as one archive',
    );
    final zip = ZipDecoder().decodeBytes(r.saved.single.bytes);
    final csv = zip.files.singleWhere((f) => f.name.endsWith('.csv'));
    final json = zip.files.singleWhere((f) => f.name == 'report.json');
    final csvText = utf8.decode(csv.content as List<int>);
    expect(csvText, contains('# 2 invoice(s)'));
    final report = jsonDecode(
      utf8.decode(json.content as List<int>),
    ) as Map<String, Object?>;
    expect(report['included'], 2);
    expect(report['clean'], isTrue);
    expect(
      (report['file'] as Map)['sha256'],
      sha256.convert(utf8.encode(csvText)).toString(),
      reason: 'the report names the very bytes beside it',
    );
  });

  testWidgets('a business that keeps a book sends the result of the check '
      'along, and the file is recorded', (tester) async {
    final check = ScriptedPeriodCheck([
      periodAnswer(exports: differentPart([neverSent('1'), neverSent('2')])),
    ]);
    final log = FakeBookPeriodRepository(today: DateTime(2026, 8));
    final r = await _openPreflight(tester, book: (check: check, log: log));
    expect(check.asked.single.siteId, 's1');
    expect(
      find.text('2 documents go out for the first time.'),
      findsOneWidget,
    );
    expect(r.saved, isEmpty);
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    await tester.pumpAndSettle();
    final zip = ZipDecoder().decodeBytes(r.saved.single.bytes);
    final file = zip.files.singleWhere((f) => f.name == 'period-check.json');
    final said = jsonDecode(utf8.decode(file.content as List<int>)) as Map;
    expect(said['result'], 'clean_first_export');
    expect(said['documents_sent_for_the_first_time'], 2);
    expect(log.exports.single.formatId, 'accountant_csv');
    expect(log.exports.single.documentCount, 2);
  });

  testWidgets('with a book too, the folder names every sale at the till: its CSV is written from the documents', (tester) async {
    final till = _Till();
    final r = await _openPreflight(
      tester,
      book: (
        check: ScriptedPeriodCheck([periodAnswer()]),
        log: FakeBookPeriodRepository(today: DateTime(2026, 8)),
      ),
      till: till,
    );
    const sentence = '40 sales at the till, €123.45 in total, are not in here.';
    expect(find.text(sentence), findsOneWidget, reason: 'said before the folder is saved');
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    for (var i = 0; i < 10 && r.saved.isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final zip = ZipDecoder().decodeBytes(r.saved.single.bytes);
    final note = zip.files.singleWhere((f) => f.name == 'till-sales.txt');
    // In the language the business writes its papers in.
    expect(
      utf8.decode(note.content as List<int>).replaceAll('\u{a0}', ' '),
      '2026\n40 Verkäufe an der Kasse, zusammen 123,45 €, sind hier nicht enthalten.\n',
    );
    // The whole year of the whole business, as the CSV beside it.
    expect(till.asked.toSet(), {
      (workspaceId: 'ws-1', from: DateTime(2026), to: DateTime(2026, 12, 31), issuerSiteId: null),
    });
  });

  testWidgets('a document voided during the review stops the save', (
    tester,
  ) async {
    final r = await _openPreflight(tester);
    await r.money.invoiceCommands.voidInvoice(r.money.invoices.first.id);
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    await tester.pumpAndSettle();
    expect(r.saved, isEmpty);
    expect(
      find.textContaining('The invoices changed while you were reviewing'),
      findsOneWidget,
    );
  });

  testWidgets('Cancel in the preflight saves nothing', (tester) async {
    final r = await _openPreflight(tester);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(r.saved, isEmpty);
    expect(find.byKey(const ValueKey('handoff-preflight')), findsNothing);
  });

  testWidgets('a save that fails says so and leaves nothing half-written', (
    tester,
  ) async {
    final r = await _openPreflight(tester, failSave: true);
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    await tester.pumpAndSettle();
    expect(r.saved, isEmpty);
    expect(tester.takeException(), isNull);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
  });

  testWidgets('#1885 — the saved file, read back on its own, accounts for '
      'every document once and each currency apart', (tester) async {
    final r = await _openPreflight(tester, prepare: (money) async {
      await money.invoiceCommands.createInvoice(
        workspaceId: 'ws-1',
        memberId: 'member-1',
        period: '2026-08',
      );
      // A second currency: never added to the first.
      money.invoices[2] = money.invoices[2].copyWith(currency: 'CHF');
    });
    await tester.tap(find.byKey(const ValueKey('handoff-save')));
    await tester.pumpAndSettle();

    final zip = ZipDecoder().decodeBytes(r.saved.single.bytes);
    final csv = utf8.decode(
      zip.files.singleWhere((f) => f.name.endsWith('.csv')).content as List<int>,
    );
    final report = jsonDecode(utf8.decode(
      zip.files.singleWhere((f) => f.name == 'report.json').content as List<int>,
    )) as Map<String, Object?>;

    // Read independently of the app's own reader: comment lines and the
    // header skipped, then the columns by the header's names.
    final lines = [
      for (final l in const LineSplitter().convert(csv))
        if (l.isNotEmpty && !l.startsWith('#')) l,
    ];
    final header = lines.first.split(',');
    final rows = [for (final l in lines.skip(1)) _cells(l)];
    String col(List<String> row, String name) => row[header.indexOf(name)];

    expect({for (final row in rows) col(row, 'invoice_number')},
        {for (final i in r.money.invoices) i.number},
        reason: 'every issued document, by its number');
    expect(rows.length, r.money.invoices.length, reason: 'and each once');

    int minor(String major) => int.parse(major.replaceAll('.', ''));
    final gross = <String, int>{};
    for (final row in rows) {
      gross.update(col(row, 'currency'), (v) => v + minor(col(row, 'gross')),
          ifAbsent: () => minor(col(row, 'gross')));
    }
    final totals = report['totals'] as Map<String, Object?>;
    expect(gross.keys.toSet(), {'EUR', 'CHF'});
    for (final currency in gross.keys) {
      final issued = (totals[currency] as Map)['issued'] as Map;
      expect(issued['gross_minor'], gross[currency],
          reason: '$currency: the report counts what the file holds');
      expect(issued['gross_minor'], r.money.invoices
          .where((i) => i.currency == currency)
          .fold<int>(0, (sum, i) => sum + i.totalCents),
          reason: '$currency: and what was issued');
    }
  });
}

/// One CSV line's cells, quotes honoured — a reader written here, apart
/// from the app's own, so the file is checked by something it did not make.
List<String> _cells(String line) {
  final cells = <String>[];
  final cell = StringBuffer();
  var quoted = false;
  for (var i = 0; i < line.length; i++) {
    final ch = line[i];
    if (quoted && ch == '"' && i + 1 < line.length && line[i + 1] == '"') {
      cell.write('"');
      i++;
    } else if (ch == '"') {
      quoted = !quoted;
    } else if (ch == ',' && !quoted) {
      cells.add(cell.toString());
      cell.clear();
    } else {
      cell.write(ch);
    }
  }
  return cells..add(cell.toString());
}
