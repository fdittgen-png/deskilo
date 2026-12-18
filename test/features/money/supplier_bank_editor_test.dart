// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5234 -- the supplier bank editor: a history that could not be read says so
// (never "none"), a blank IBAN is refused instead of clearing, removing is an
// explicit switch with its consequence shown first, and a refused save keeps
// what was typed and says why -- on a phone and at the desk.
import 'dart:async';

import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_bank_dialog.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_workspace_context.dart';

/// The demo repository, with a history read and a save that can fail or wait.
class _Repo extends FakeSupplierRepository {
  bool failHistory = false;
  bool failSave = false;
  Completer<void>? historyGate;
  final saves = <(String, String, String)>[];

  @override
  Future<List<SupplierBankRevision>> fetchBankHistory(String workspaceId, String supplierId) async {
    await historyGate?.future;
    if (failHistory) throw StateError('history read failed');
    return super.fetchBankHistory(workspaceId, supplierId);
  }

  @override
  Future<int> setBank(String supplierId, {required String accountHolder, required String iban, required String bic}) {
    saves.add((accountHolder, iban, bic));
    if (failSave) throw StateError('refused');
    return super.setBank(supplierId, accountHolder: accountHolder, iban: iban, bic: bic);
  }
}

const _sizes = [Size(390, 844), Size(1440, 900)];
final _en = lookupAppLocalizations(const Locale('en'));
const _iban = 'FR7630006000011234567890189';

Finder _field(String key) => find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(TextField));

String _text(WidgetTester tester, String key) => tester.widget<TextField>(_field(key)).controller!.text;

/// Opens the editor of a new supplier; the answer lands in [result].
Future<(_Repo, Supplier)> _open(
  WidgetTester tester,
  Size size,
  List<int?> result, {
  void Function(_Repo repo)? setUp,
  bool settle = true,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = _Repo();
  await repo.save('ws', const SupplierDraft(name: 'Matériel Durand'));
  final supplier = (await repo.fetchSuppliers('ws')).single;
  setUp?.call(repo);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        supplierRepositoryProvider.overrideWithValue(repo),
        testSwitchableReadyWorkspaceContext(),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              key: const ValueKey('open'),
              onPressed: () async => result.add(await showSupplierBankDialog(context, 'ws', supplier)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    await tester.pump(const Duration(milliseconds: 500));
  }
  return (repo, supplier);
}

Future<void> _save(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('supplier-bank-save')));
  await tester.tap(find.byKey(const ValueKey('supplier-bank-save')));
  await tester.pumpAndSettle();
}

void main() {
  for (final size in _sizes) {
    final at = '${size.width.toInt()} wide';

    testWidgets('$at: a failed history read says unavailable, not none, and Try again keeps the draft', (tester) async {
      final result = <int?>[];
      final (repo, _) = await _open(tester, size, result, setUp: (r) => r.failHistory = true);
      expect(find.text(_en.suppliersBankHistoryUnavailable), findsOneWidget);
      expect(find.byKey(const ValueKey('supplier-bank-none')), findsNothing);

      await tester.enterText(_field('supplier-bank-iban'), _iban);
      repo.failHistory = false;
      await tester.tap(find.byKey(const ValueKey('supplier-bank-history-retry')));
      await tester.pumpAndSettle();
      expect(find.text(_en.suppliersBankHistoryUnavailable), findsNothing);
      expect(find.byKey(const ValueKey('supplier-bank-none')), findsOneWidget);
      expect(_text(tester, 'supplier-bank-iban'), _iban);
      expect(tester.takeException(), isNull);
    });

    testWidgets('$at: while the history is read it shows progress, not none', (tester) async {
      final result = <int?>[];
      final gate = Completer<void>();
      await _open(tester, size, result, setUp: (r) => r.historyGate = gate, settle: false);
      expect(find.byKey(const ValueKey('supplier-bank-none')), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      gate.complete();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('supplier-bank-none')), findsOneWidget);
    });

    testWidgets('$at: a blank IBAN is refused under the field, nothing is sent', (tester) async {
      final result = <int?>[];
      final (repo, _) = await _open(tester, size, result);
      await tester.enterText(_field('supplier-bank-holder'), 'Durand SARL');
      await _save(tester);
      expect(find.text(_en.suppliersBankIbanNeeded), findsOneWidget);
      expect(repo.saves, isEmpty);
      expect(result, isEmpty, reason: 'the editor stays open');
      expect(_text(tester, 'supplier-bank-holder'), 'Durand SARL');
    });

    testWidgets('$at: removing is a switch that shows what it does, then one blank revision', (tester) async {
      final result = <int?>[];
      final (repo, supplier) = await _open(tester, size, result);
      expect(find.byKey(const ValueKey('supplier-bank-clear-preview')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('supplier-bank-clear')));
      await tester.pumpAndSettle();
      expect(find.text(_en.suppliersBankClearPreview), findsOneWidget);
      expect(find.byKey(const ValueKey('supplier-bank-iban')), findsNothing);
      await _save(tester);
      expect(repo.saves, [('', '', '')]);
      expect(result, [1]);
      expect((await repo.fetchBankHistory('ws', supplier.id)).single.validation, BankValidation.cleared);
    });

    testWidgets('$at: a refused save keeps the input, says why, and saves once on retry', (tester) async {
      final result = <int?>[];
      final (repo, _) = await _open(tester, size, result, setUp: (r) => r.failSave = true);
      await tester.enterText(_field('supplier-bank-holder'), 'Durand SARL');
      await tester.enterText(_field('supplier-bank-iban'), _iban);
      await tester.enterText(_field('supplier-bank-bic'), 'BNPAFRPP');
      await _save(tester);
      expect(find.text(_en.suppliersBankRefused), findsOneWidget);
      expect(result, isEmpty, reason: 'the editor stays open');
      expect(_text(tester, 'supplier-bank-holder'), 'Durand SARL');
      expect(_text(tester, 'supplier-bank-iban'), _iban);
      expect(_text(tester, 'supplier-bank-bic'), 'BNPAFRPP');

      repo.failSave = false;
      await _save(tester);
      expect(result, [1]);
      expect(repo.saves, hasLength(2));
      expect(repo.saves.last, ('Durand SARL', _iban, 'BNPAFRPP'));
    });
  }

  testWidgets('the history shows each revision with its account masked', (tester) async {
    final result = <int?>[];
    await _open(tester, _sizes.first, result, setUp: (r) {
      final id = r.suppliers.single.id;
      unawaited(r.setBank(id, accountHolder: 'Durand SARL', iban: _iban, bic: 'BNPAFRPP'));
    });
    final line = tester.widget<Text>(find.byKey(const ValueKey('supplier-bank-rev-1'))).data!;
    expect(line, contains('0189'));
    expect(line, isNot(contains(_iban)));
  });
}
