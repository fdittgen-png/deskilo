// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the count of bank movements to match and the page it opens are
// one thing. Asked for that work, the page opens the one statement that has
// some, or lists every statement that has some with a total that is the
// count; it says that nothing is left only from an answer read after it was
// opened; it goes back in one step to where the person came from; and
// opening, choosing and going back write nothing. Without the word in its
// address it is the page that loads a file, as ever.
import 'dart:async';

import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/core/data/unreadable_rows.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/screens/accounting_status.dart';
import 'package:deskilo/features/money/presentation/screens/bank_statements_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'x',
);

const _phone = Size(390, 844);
const _laptop = Size(1280, 800);
const _desk = Size(1440, 900);

/// A server that keeps statements, answers what is read and records every other call as a write.
class _RecordingBank implements BankStatementRepository {
  _RecordingBank(this.lines);

  /// The movements of each statement, by its id; the statement of the highest number is the newest.
  final Map<String, List<StoredBankLine>> lines;

  /// The name of everything called that is not a read.
  final writes = <String>[];

  /// How many times the statements were read.
  int reads = 0;

  /// Fails the reads of the statements while it is true.
  bool fails = false;

  /// Whether a statement is one this version cannot read, and so is left out of the answer and counted.
  bool leavesOut = false;

  /// Holds the answer to a read of the statements back until it completes.
  Completer<void>? held;

  /// Settles the movement [id], as another person or an earlier act would.
  void settle(String id) {
    for (final all in lines.values) {
      final at = all.indexWhere((l) => l.id == id);
      if (at >= 0) all[at] = all[at].copyWith(status: BankLineStatus.matched);
    }
  }

  @override
  Future<List<StoredBankStatement>> fetchStatements(String workspaceId) async {
    reads++;
    await held?.future;
    if (fails) throw StateError('the statements could not be read (test)');
    final left = leavesOut ? const {'unknown': 'format'} : const <String, String>{};
    UnreadableRows.instance.record(bankStatementsArea(workspaceId), 'statements', left, scope: workspaceId);
    return [
      for (final (i, e) in lines.entries.indexed)
        StoredBankStatement(
          id: e.key,
          format: BankFileFormat.camt053,
          account: 'Account ${e.key}',
          currency: 'EUR',
          from: DateTime.utc(2026, 12 - i),
          to: DateTime.utc(2026, 12 - i, 28),
          lineCount: e.value.length,
          openCount: e.value.where((l) => l.isToDo).length,
        ),
    ];
  }

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => [...lines[statementId]!];

  @override
  Future<Map<String, BankLastTime>> fetchLastTime(String statementId) async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    writes.add(invocation.memberName.toString());
    throw UnimplementedError('a write: ${invocation.memberName}');
  }
}

/// The movements of the statement [id]: [count] of them, of which [open] wait, mixed with the settled ones.
List<StoredBankLine> _lines(String id, int count, int open) {
  // every second movement is settled first, then the others, so that the bank's order mixes both
  final settled = [
    for (var i = 0; i < count; i += 2) i,
    for (var i = 1; i < count; i += 2) i,
  ].take(count - open).toSet();
  return [
    for (var i = 0; i < count; i++)
      StoredBankLine(
        id: '$id-$i',
        position: i + 1,
        bookingDate: DateTime.utc(2026, 12, 1 + i),
        valueDate: DateTime.utc(2026, 12, 1 + i),
        amountCents: 1000 + i,
        currency: 'EUR',
        status: settled.contains(i) ? BankLineStatus.matched : BankLineStatus.open,
      ),
  ];
}

/// Four statements with nothing to do, and a fifth with 6 of 23 movements explained.
_RecordingBank _oneWithWork() => _RecordingBank({
  for (final id in const ['s1', 's2', 's3', 's4']) id: _lines(id, 4, 0),
  's5': _lines('s5', 23, 17),
});

/// Three statements with work, 17, 3 and 1, between two that are complete.
_RecordingBank _severalWithWork() => _RecordingBank({
  's1': _lines('s1', 4, 0),
  's2': _lines('s2', 23, 17),
  's3': _lines('s3', 5, 3),
  's4': _lines('s4', 4, 0),
  's5': _lines('s5', 2, 1),
});

/// Opens [address] from the queue the person stands on; [queueReads] keeps the statements read there, as the count does.
Future<ProviderContainer> _open(
  WidgetTester tester,
  BankStatementRepository bank, {
  Size size = _desk,
  String address = Routes.moneyBankToMatch,
  bool queueReads = false,
  void Function()? sinceTheCount,
  List<Invoice> invoices = const [],
  bool settle = true,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/queue',
    routes: [
      GoRoute(
        path: '/queue',
        builder: (context, _) => Scaffold(
          body: Column(
            children: [
              const Text('The queue'),
              TextButton(onPressed: () => unawaited(context.push(address)), child: const Text('Open the work')),
              // the door of the accounting status, as its tile presses it
              TextButton(onPressed: bankStatementsDoor(context), child: const Text('Open the tile')),
            ],
          ),
        ),
      ),
      GoRoute(
        path: Routes.moneyBank,
        builder: (_, state) =>
            BankStatementsScreen(matching: state.uri.queryParameters.containsKey(BankStatementsScreen.matchQuery)),
      ),
    ],
  );
  addTearDown(router.dispose);
  final demo = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 12, 26));
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        invalidationLookupProvider.overrideWithValue(invalidationFor), // a match is read again by its table
        bankStatementRepositoryProvider.overrideWithValue(bank),
        bankAccountRepositoryProvider.overrideWithValue(FakeBankAccountRepository(demo)),
        invoicesProvider.overrideWith((ref) async => invoices),
        invoiceMatchesProvider.overrideWith((ref) async => {}),
        currentWorkspaceProvider.overrideWith((ref) async => _workspace),
        myMemberProvider.overrideWith((ref) async => null),
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.issueInvoices,
          WorkspacePermission.recordOutgoingPayments,
        }),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.text('The queue')));
  if (queueReads) {
    final kept = container.listen(bankStatementsProvider(_workspace.id), (_, _) {});
    addTearDown(kept.close);
    await tester.pumpAndSettle();
  }
  sinceTheCount?.call();
  await tester.tap(find.text('Open the work'));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  }
  return container;
}

/// Reads the statements and the movements of [id] again, as the page does after an act.
Future<void> _readAgain(WidgetTester tester, ProviderContainer container, String id) async {
  container
    ..invalidate(bankWorkListProvider(id))
    ..invalidate(bankStatementsProvider(_workspace.id));
  await tester.pumpAndSettle();
}

/// The movements of the statement [id], open on the page.
Finder _movementsOf(String id) => find.byKey(ValueKey('bank-page-lines-$id'));

/// The row of the statement [id].
Finder _statement(String id) => find.byKey(ValueKey('bank-statement-$id'));

const _none = 'Nothing is left to match.';

void main() {
  tearDown(UnreadableRows.instance.reset);

  for (final size in const [_phone, _laptop, _desk]) {
    final at = '(${size.width.toInt()})';
    testWidgets('one statement with work opens by itself, its open movements first, and one back returns $at', (
      tester,
    ) async {
      final bank = _oneWithWork();
      await _open(tester, bank, size: size);
      expect(_movementsOf('s5').hitTestable(), findsOneWidget);
      // what is to do of how many, then the open movements, then the settled ones under their own heading
      expect(find.text('23 movements, 17 to do').hitTestable(), findsWidgets);
      final list = find.descendant(of: _movementsOf('s5'), matching: find.byType(Scrollable)).first;
      final shown = <String>[];
      for (var i = 0; i < 60 && !shown.contains('s5-10'); i++) {
        for (final e in find.descendant(of: list, matching: find.byType(ListTile)).evaluate()) {
          final id = (e.widget.key! as ValueKey<String>).value.replaceFirst('bank-line-tile-', '');
          if (!shown.contains(id)) shown.add(id);
        }
        await tester.drag(list, const Offset(0, -200));
        await tester.pump();
      }
      await tester.pumpAndSettle();
      final toDo = {for (final l in bank.lines['s5']!) if (l.isToDo) l.id};
      expect(shown.take(17).toSet(), toDo, reason: 'the open ones first');
      expect(shown, hasLength(23), reason: 'and every settled one after them');
      expect(find.text('Done (6)'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('The queue'), findsOneWidget, reason: 'one back');
      expect(bank.writes, isEmpty);
    });

    testWidgets('several statements with work stand first with their total, the others and the import below $at', (
      tester,
    ) async {
      final bank = _severalWithWork();
      await _open(tester, bank, size: size);
      expect(find.byKey(const ValueKey('bank-page-map')), findsNothing, reason: 'the person chooses');
      final total = find.text('Match 21 bank movements');
      expect(total.hitTestable(), findsOneWidget);
      double top(Finder f) => tester.getTopLeft(f).dy;
      for (final id in const ['s2', 's3', 's5']) {
        expect(_statement(id).hitTestable(), findsOneWidget);
        expect(top(_statement(id)), greaterThan(top(total)));
      }
      final import = find.byKey(const ValueKey('bank-import'), skipOffstage: false);
      expect(top(import), greaterThan(top(_statement('s5'))));
      final completed = find.text('Completed statements', skipOffstage: false);
      await tester.scrollUntilVisible(_statement('s4'), 100, scrollable: find.byType(Scrollable).first);
      expect(completed, findsOneWidget);
      expect(top(_statement('s4')), greaterThan(top(completed)));
      await tester.scrollUntilVisible(_statement('s3'), -100, scrollable: find.byType(Scrollable).first);

      await tester.tap(_statement('s3'));
      await tester.pumpAndSettle();
      expect(_movementsOf('s3').hitTestable(), findsOneWidget);
      if (size == _phone) {
        // chosen by a tap: back is the list it was chosen from
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(total.hitTestable(), findsOneWidget);
      }
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('The queue'), findsOneWidget);
      expect(bank.writes, isEmpty);
    });

    testWidgets('settled since the count was shown: nothing is left, from a fresh read $at', (tester) async {
      final bank = _RecordingBank({'s1': _lines('s1', 4, 0), 's2': _lines('s2', 3, 1)});
      await _open(tester, bank, size: size, queueReads: true, sinceTheCount: () => bank.settle('s2-1'));
      expect(bank.reads, 2, reason: 'the count read it, and the page read it again');
      expect(find.text(_none).hitTestable(), findsOneWidget);
      expect(find.byKey(const ValueKey('bank-page-map')), findsNothing);
      expect(find.byKey(const ValueKey('bank-import')).hitTestable(), findsOneWidget);
      expect(_statement('s2'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('The queue'), findsOneWidget);
      expect(bank.writes, isEmpty);
    });
  }

  testWidgets('a list still being read says so, and one that could not be read is read again', (tester) async {
    final bank = _oneWithWork()..held = Completer<void>();
    await _open(tester, bank, size: _phone, settle: false);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(_none), findsNothing);
    bank
      ..fails = true
      ..held!.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')).hitTestable(), findsOneWidget);
    expect(find.text(_none), findsNothing);
    bank.fails = false;
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await tester.pumpAndSettle();
    expect(_movementsOf('s5').hitTestable(), findsOneWidget, reason: 'the choice is made when the list was read');
  });

  testWidgets('after the last movement the page offers the next statement and does not jump to it', (tester) async {
    final bank = _RecordingBank({'s1': _lines('s1', 3, 1), 's2': _lines('s2', 5, 3)});
    final container = await _open(tester, bank);
    await tester.tap(_statement('s1'));
    await tester.pumpAndSettle();
    final next = find.byKey(const ValueKey('bank-work-next'));
    expect(next, findsNothing, reason: 'one is still to do');
    bank.settle(bank.lines['s1']!.singleWhere((l) => l.isToDo).id);
    await _readAgain(tester, container, 's1');
    expect(_movementsOf('s1').hitTestable(), findsOneWidget, reason: 'what the person has open stays');
    expect(find.text('Nothing is left to match in this statement.'), findsOneWidget);
    expect(find.descendant(of: next, matching: find.textContaining('Account s2')), findsOneWidget);
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(_movementsOf('s2').hitTestable(), findsOneWidget);
    expect(next, findsNothing);
  });

  testWidgets('after the last movement of all the page says that nothing is left', (tester) async {
    final bank = _RecordingBank({'s1': _lines('s1', 3, 1), 's2': _lines('s2', 2, 0)});
    final container = await _open(tester, bank, size: _phone);
    bank.settle(bank.lines['s1']!.singleWhere((l) => l.isToDo).id);
    await _readAgain(tester, container, 's1');
    expect(_movementsOf('s1').hitTestable(), findsOneWidget);
    expect(find.text(_none).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-work-next')), findsNothing);
  });

  testWidgets('the choice by the work is made once: a statement the person chose stays', (tester) async {
    final bank = _oneWithWork();
    final container = await _open(tester, bank);
    await tester.scrollUntilVisible(_statement('s1'), 100, scrollable: find.byType(Scrollable).first);
    await tester.tap(_statement('s1'));
    await tester.pumpAndSettle();
    await _readAgain(tester, container, 's1');
    expect(_movementsOf('s1'), findsOneWidget);
    expect(_movementsOf('s5'), findsNothing);
  });

  testWidgets('with a statement this version cannot read the page neither chooses nor says that nothing is left', (
    tester,
  ) async {
    final bank = _RecordingBank({'s1': _lines('s1', 3, 1)})..leavesOut = true;
    final container = await _open(tester, bank);
    expect(find.byKey(const ValueKey('bank-page-map')), findsNothing);
    expect(find.text('Match 1 bank movement').hitTestable(), findsOneWidget);
    bank.settle('s1-1');
    await _readAgain(tester, container, 's1');
    expect(find.text(_none), findsNothing);
  });

  testWidgets('on a phone the movements opened by the work can be left for all the statements', (tester) async {
    await _open(tester, _oneWithWork(), size: _phone);
    await tester.tap(find.byKey(const ValueKey('bank-lines-close')));
    await tester.pumpAndSettle();
    expect(find.text('Match 17 bank movements').hitTestable(), findsOneWidget);
    expect(_statement('s5').hitTestable(), findsOneWidget);
  });

  testWidgets('without the word in its address the page begins with the file', (tester) async {
    await _open(tester, _oneWithWork(), address: Routes.moneyBank);
    expect(find.byKey(const ValueKey('bank-page-load')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-page-map')), findsNothing);
    await tester.ensureVisible(_statement('s5'));
    await tester.pumpAndSettle();
    await tester.tap(_statement('s5'));
    await tester.pumpAndSettle();
    double top(String line) => tester.getTopLeft(find.byKey(ValueKey('bank-line-$line'))).dy;
    expect([top('s5-0'), top('s5-1'), top('s5-2')], orderedEquals([top('s5-0'), top('s5-1'), top('s5-2')]..sort()));
    expect(find.byKey(const ValueKey('bank-lines-done')), findsNothing);
  });

  testWidgets('the tile of the accounting status opens the same work and is returned to', (tester) async {
    final bank = _oneWithWork();
    await _open(tester, bank);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Open the tile'));
    await tester.pumpAndSettle();
    expect(_movementsOf('s5').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('The queue'), findsOneWidget);
    expect(bank.writes, isEmpty);
  });

  testWidgets('a match confirmed on the page is followed by what comes next', (tester) async {
    final money = DemoMoney()..invoices.add(_invoice);
    final bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 12, 26));
    final sure = await _import(bank, 'a', reference: 'RF18539007547034');
    final other = await _import(bank, 'b');
    await _open(tester, bank, invoices: money.invoices);
    await tester.tap(_statement(sure));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bank-confirm-references')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('bank-batch-confirm')));
    await tester.pumpAndSettle();
    expect((await bank.fetchLines(sure)).single.isToDo, isFalse);
    expect(_movementsOf(sure), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('bank-work-next')));
    await tester.pumpAndSettle();
    expect(_movementsOf(other), findsOneWidget);
  });
}

/// The invoice the reference of one movement names.
final _invoice = Invoice(
  id: 'id-1',
  workspaceId: 'ws-1',
  memberId: 'm1',
  number: '539007547034',
  issuedAt: DateTime.utc(2026, 11, 2),
  title: 'Rent',
  lines: const [],
  totalCents: 8050,
  currency: 'EUR',
  memberName: 'Demo Member',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

/// Imports a statement of one movement in of 80.50 with [reference]; [mark] tells two of them apart. Returns its id.
Future<String> _import(FakeBankStatementRepository bank, String mark, {String reference = ''}) async {
  final day = DateTime.utc(2026, 12, 20);
  final result = await bank.importStatement(
    'ws-1',
    statement: BankStatement(
      format: BankFileFormat.camt053,
      account: 'CH9300762011623852957',
      currency: 'EUR',
      lines: [
        BankLine(
          position: 1,
          bookingDate: day,
          valueDate: day,
          amountCents: 8050,
          currency: 'EUR',
          reference: reference,
          transactionId: 'T$mark',
        ),
      ],
    ),
    sourceSha256: mark * 64,
    fileName: '$mark.xml',
  );
  return result.statementId;
}
