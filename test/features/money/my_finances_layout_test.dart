// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2557 C4 — Me › Finances: the sums beside the documents in a wide window
// and over them on a phone, each document with Open and, behind its three
// dots, Export; the period and type filters the documents' own facts
// support; the coverage at the end of the results, naming each host that
// answered with each of its workspaces, and over them a host that did not;
// and the CSV saying inside the file that a host was unavailable.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/ui/me_kit/me_page.dart' show MePanel;
import 'package:deskilo/features/money/domain/finance_filter.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/own_finance_csv.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/providers/account_activity_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/my_finances_screen.dart' show invoice, openMenuOf;

const _remote = 'https://two.example';

List<String> _lines(Uint8List bytes) =>
    utf8.decode(bytes).split('\r\n')..removeLast();

class _Saver {
  final files = <String, Uint8List>{};

  Future<SaveOutcome> save({
    required Uint8List bytes,
    required String fileName,
  }) async {
    files[fileName] = bytes;
    return const SavedFile('Download/doc.csv');
  }
}

FinanceInvoice _dated(String id, DateTime issuedAt, {int total = 10000}) =>
    FinanceInvoice(
      timezone: 'Europe/Paris',
      id: id,
      workspaceId: 'ws-Office A',
      workspaceName: 'Office A',
      number: 'INV-$id',
      issuedAt: issuedAt,
      totalCents: total,
      paidCents: 0,
      currency: 'EUR',
      state: FinanceState.paid,
    );

/// The screen over a home host with [home]'s documents, and a connected
/// host with [remote]'s documents that is selected when [selectRemote].
Future<({FakeAccountActivityRepository remote, _Saver saver})> _pump(
  WidgetTester tester, {
  required Size size,
  required FinanceOverview home,
  FinanceOverview remote = const FinanceOverview(),
  bool remoteDown = false,
  bool selectRemote = false,
}) async {
  final saver = _Saver();
  final remoteRepo = FakeAccountActivityRepository(installationId: 'inst-home')
    ..unavailable = remoteDown
    ..financeOverview = remote;
  await pumpApp(
    tester,
    const MyFinancesScreen(),
    size: size,
    overrides: [
      ...standardTestOverrides(
        auth: FakeAuthRepository.signedIn(),
        accountActivity: FakeAccountActivityRepository(installationId: 'inst-home')
          ..financeOverview = home,
      ),
      selectedWorkspaceAccountActivityRepositoryProvider.overrideWithValue(
        remoteRepo,
      ),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(saver.save),
    ],
  );
  await tester.pump();
  if (selectRemote) {
    ProviderScope.containerOf(tester.element(find.byType(MyFinancesScreen)))
        .read(selectedWorkspaceHostProvider.notifier)
        .select('ws-Remote Two', _remote);
  }
  await tester.pumpAndSettle();
  return (remote: remoteRepo, saver: saver);
}

void main() {
  group('the filters', () {
    test('period and type keep only what the documents\' own facts say', () {
      final overview = FinanceOverview(
        invoices: [
          _dated('a', DateTime(2025, 6, 2)),
          _dated('b', DateTime(2026, 6, 2)),
          _dated('c', DateTime(2026, 7, 2), total: -500),
        ],
      );
      expect(financeYears(overview), [2026, 2025]);
      expect(
        const FinanceFilter(year: 2025)
            .apply(overview)
            .invoices
            .map((i) => i.id),
        ['a'],
      );
      expect(
        const FinanceFilter(type: FinanceDocType.creditNote)
            .apply(overview)
            .invoices
            .map((i) => i.id),
        ['c'],
      );
      expect(
        const FinanceFilter(
          year: 2026,
          type: FinanceDocType.invoice,
        ).apply(overview).invoices.map((i) => i.id),
        ['b'],
      );
    });

    test('newest first; the qualified id breaks a tie between hosts', () {
      final day = DateTime.utc(2026, 9);
      final sorted = newestFirst([
        _dated('1', day),
        FinanceInvoice(
          timezone: 'Europe/Paris',
          id: '1',
          workspaceId: 'ws-0',
          workspaceName: 'Zero',
          number: 'Z-1',
          issuedAt: day,
          totalCents: 1,
          paidCents: 0,
          currency: 'EUR',
          state: FinanceState.paid,
        ),
        _dated('2', DateTime.utc(2026, 10)),
      ]);
      expect(sorted.map((i) => '${i.workspaceId}:${i.id}'), [
        'ws-Office A:2',
        'ws-0:1',
        'ws-Office A:1',
      ]);
    });
  });

  group('the CSV says when a host was unavailable', () {
    test('a note row per host that did not answer, through csvCell', () {
      final rows = _lines(
        ownFinanceCsv(
          FinanceOverview(invoices: [invoice('1')]).withUnavailable(_remote),
        ),
      );
      expect(rows, hasLength(3));
      expect(rows[1], startsWith('"INV-1"'));
      expect(rows[2], '"# unavailable_source","two.example",,,,,,,,,,,,,,,,,');
    });

    test('every host answered: no note row', () {
      final rows = _lines(
        ownFinanceCsv(
          FinanceOverview(invoices: [invoice('1')]).answeredBy(null),
        ),
      );
      expect(rows, hasLength(2));
      expect(rows.any((r) => r.contains('# unavailable_source')), isFalse);
    });
  });

  testWidgets('a wide window has the sums in a panel beside the documents, '
      'each with Open and Export; Export writes that one document', (tester) async {
    final hosts = await _pump(
      tester,
      size: const Size(1440, 1000),
      home: FinanceOverview(
        invoices: [
          invoice('1'),
          invoice('2', ws: 'Office B'),
        ],
      ),
    );
    final row = find.byKey(const ValueKey('finances-invoice-1'));
    final sums = find.descendant(
      of: find.byType(MePanel),
      matching: find.byKey(const ValueKey('finances-summary')),
    );
    expect(sums, findsOneWidget);
    expect(tester.getTopLeft(sums).dx, greaterThan(tester.getTopRight(row).dx));
    // Who issued it, first in the line of its day.
    expect(
      find.descendant(of: row, matching: find.textContaining(RegExp('^Office A · '))),
      findsOneWidget,
    );
    // Document state and payment state are two facts, side by side.
    expect(
      find.descendant(of: row, matching: find.text('Invoice · Unpaid')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byKey(const ValueKey('finances-open-1')),
      ),
      findsOneWidget,
    );
    await openMenuOf(tester, '2');
    await tester.tap(find.byKey(const ValueKey('finances-export-2')));
    await tester.pumpAndSettle();
    final file = hosts.saver.files.entries.single;
    expect(file.key, startsWith('deskilo-my-documents-office-b-inv-2-'));
    final rows = _lines(file.value);
    expect(rows, hasLength(2));
    expect(rows[1], startsWith('"INV-2","Office B"'));
  });

  testWidgets('a phone has one column: the sums over the documents, Open and '
      'Export on each document', (tester) async {
    await _pump(
      tester,
      size: const Size(390, 844),
      home: FinanceOverview(invoices: [invoice('1')]),
    );
    expect(find.byType(MePanel), findsNothing);
    final row = find.byKey(const ValueKey('finances-invoice-1'));
    expect(
      tester.getBottomLeft(find.byKey(const ValueKey('finances-summary'))).dy,
      lessThan(tester.getTopLeft(row).dy),
    );
    expect(
      find.descendant(
        of: row,
        matching: find.byKey(const ValueKey('finances-open-1')),
      ),
      findsOneWidget,
    );
    await openMenuOf(tester, '1');
    expect(find.byKey(const ValueKey('finances-export-1')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the type filter narrows the list to credit notes and back', (
    tester,
  ) async {
    await _pump(
      tester,
      size: const Size(800, 1400),
      home: FinanceOverview(
        invoices: [
          invoice('1'),
          invoice('cn', total: -2000, state: FinanceState.refunded),
        ],
      ),
    );
    Future<void> only(String type) async {
      await tester.tap(find.byKey(const ValueKey('finances-period')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(ValueKey('finances-type-$type')));
      await tester.pumpAndSettle();
    }

    // The credit note is settled: it is among the paid documents.
    await tester.tap(find.byKey(const ValueKey('finances-tab-paid')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finances-invoice-cn')), findsOneWidget);
    await only('invoice');
    expect(find.byKey(const ValueKey('finances-invoice-cn')), findsNothing);
    expect(find.byKey(const ValueKey('finances-paid-empty')), findsOneWidget);
    await only('creditNote');
    expect(find.byKey(const ValueKey('finances-invoice-cn')), findsOneWidget);
    expect(find.byKey(const ValueKey('finances-invoice-1')), findsNothing);
    await only('all');
    expect(find.byKey(const ValueKey('finances-invoice-cn')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('finances-tab-outstanding')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('finances-invoice-1')), findsOneWidget);
  });

  testWidgets('coverage names each host that answered with each of its '
      'workspaces; a host down is named on its own and recovers', (
    tester,
  ) async {
    final hosts = await _pump(
      tester,
      size: const Size(800, 1400),
      home: FinanceOverview(invoices: [invoice('1'), invoice('2')]),
      remote: FinanceOverview(invoices: [invoice('w1', ws: 'Remote Two')]),
      remoteDown: true,
      selectRemote: true,
    );
    final home = find.byKey(const ValueKey('finances-coverage-home'));
    expect(home, findsOneWidget);
    expect(
      find.descendant(
        of: home,
        matching: find.textContaining('Office A: 2 documents'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('finances-coverage-two.example')),
      findsNothing,
      reason: 'a host that did not answer is never listed as read',
    );
    expect(
      find.byKey(const ValueKey('finances-source-unavailable-two.example')),
      findsOneWidget,
    );

    hosts.remote.unavailable = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('finances-source-unavailable-two.example')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('finances-coverage-two.example')),
        matching: find.textContaining('Remote Two: 1 document'),
      ),
      findsOneWidget,
    );
  });
}
