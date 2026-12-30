// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2477 -- the platform owner's editor of the tax reference store: the
// owner sees the values in force, creates a NEW version through the form
// (the old one is closed, not edited) and reads the history; anyone else
// who opens the screen sees no value and no way to add one.
import 'package:deskilo/core/demo/data/tax_reference_repository.dart';
import 'package:deskilo/core/instance/tax_reference_bundle_asset.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/presentation/screens/tax_reference_screen.dart';
import 'package:deskilo/features/money/providers/tax_reference_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/record_row_action.dart';

FakeTaxReferenceRepository _store() => FakeTaxReferenceRepository([
      const TaxReferenceRow(
        id: 't1',
        country: 'FR',
        key: 'standard',
        validFrom: '2020-01-01',
        value: RateValue(
            label: 'Standard 20 %', percent: 20, group: 'standard', category: 'S'),
        source: 'CGI art. 278',
        confirmed: true,
      ),
    ]);

Future<void> _pump(WidgetTester tester, FakeTaxReferenceRepository store,
    {required bool owner}) async {
  await tester.binding.setSurfaceSize(const Size(800, 2000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(ProviderScope(
    overrides: [
      authStateProvider.overrideWith((ref) => Stream.value('admin-1')),
      taxReferenceRepositoryProvider.overrideWithValue(store),
      taxReferenceBundleLoaderProvider
          .overrideWithValue(() async => const TaxReferenceSet([])),
      clockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 10, 13))), realClockProvider.overrideWithValue(FixedClock(DateTime.utc(2026, 10, 13))),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: TaxReferenceScreen(canEdit: owner),
    ),
  ));
  await tester.pumpAndSettle();
}

const _planned = TaxReferenceRow(
  id: 't2',
  country: 'FR',
  key: 'standard',
  validFrom: '2028-01-01',
  value: RateValue(
      label: 'Standard 21 %', percent: 21, group: 'standard', category: 'S'),
  source: 'Bill 2027',
  confirmed: false,
);

FakeTaxReferenceRepository _storeWithPlanned() {
  final store = _store();
  store.rows[0] = store.rows[0].closedOn('2028-01-01');
  store.rows.add(_planned);
  return store;
}

void main() {
  // #2565 -- a planned change is confirmed when the law passes or withdrawn
  // when it does not come into force; a version in force offers neither.
  testWidgets('the owner withdraws a planned version; the one in force is open again',
      (tester) async {
    final store = _storeWithPlanned();
    await _pump(tester, store, owner: true);
    await tapRowAction(tester, 'tax-reference', 'history', 'rate-FR-standard');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tax-ref-withdraw-t1')), findsNothing,
        reason: 'a confirmed version in force offers nothing');
    expect(find.byKey(const ValueKey('tax-ref-confirm-t1')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('tax-ref-withdraw-t2')));
    await tester.pumpAndSettle();
    await tester.enterText(
        find.byKey(const ValueKey('tax-ref-withdraw-reason')), 'The vote failed');
    await tester.tap(find.byKey(const ValueKey('tax-ref-withdraw-submit')));
    await tester.pumpAndSettle();
    expect(store.rows, hasLength(1));
    expect(store.rows.single.validTo, isNull);
  });

  testWidgets('the owner confirms a planned version; only the flag moves',
      (tester) async {
    final store = _storeWithPlanned();
    await _pump(tester, store, owner: true);
    await tapRowAction(tester, 'tax-reference', 'history', 'rate-FR-standard');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('tax-ref-confirm-t2')));
    await tester.pumpAndSettle();
    expect(store.rows, hasLength(2));
    expect(store.rows.last.confirmed, isTrue);
    expect((store.rows.last.value as RateValue).percent, 21);
    expect(store.rows.last.validFrom, '2028-01-01');
  });

  testWidgets('the owner creates a new version; the old one is closed and the history lists both',
      (tester) async {
    final store = _store();
    await _pump(tester, store, owner: true);
    expect(find.textContaining('Standard 20 %'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('tax-reference-rate-FR-standard')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('tax-ref-percent')), '21');
    await tester.enterText(find.byKey(const ValueKey('tax-ref-label')), 'Standard 21 %');
    await tester.enterText(find.byKey(const ValueKey('tax-ref-valid_from')), '2027-01-01');
    await tester.enterText(find.byKey(const ValueKey('tax-ref-source')), 'Finance act 2027');
    await tester.ensureVisible(find.byKey(const ValueKey('tax-reference-save')));
    await tester.tap(find.byKey(const ValueKey('tax-reference-save')));
    await tester.pumpAndSettle();

    expect(store.rows, hasLength(2));
    expect(store.rows.first.validTo, '2027-01-01', reason: 'the version in force is closed');
    expect((store.rows.last.value as RateValue).percent, 21);
    expect(store.rows.last.source, 'Finance act 2027');
    // Today is 2026-10-13: the list still shows the version in force.
    expect(find.textContaining('Standard 20 %'), findsOneWidget);

    await tapRowAction(tester, 'tax-reference', 'history', 'rate-FR-standard');
    await tester.pumpAndSettle();
    expect(find.textContaining('Standard 21 %'), findsOneWidget);
    expect(find.textContaining('until Jan 1, 2027'), findsOneWidget);
  });

  testWidgets('a new version of a tax point keeps when goods fall due', (tester) async {
    final store = _store()
      ..rows.add(const TaxReferenceRow(
        id: 'p1',
        country: 'FR',
        key: 'policy',
        validFrom: '2020-01-01',
        value: TaxPointValue(standard: 'receipt', invoiceOption: true, cashOption: false, goods: 'delivery'),
        source: 'CGI art. 269',
        confirmed: false,
      ));
    await _pump(tester, store, owner: true);
    final domain = find.byKey(ValueKey('tax-reference-domain-${TaxDomain.taxPoint.wire}'));
    await tester.ensureVisible(domain);
    await tester.tap(domain);
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('tax-reference-tax_point-FR-policy')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(find.byKey(const ValueKey('tax-ref-valid_from')), '2027-01-01');
    await tester.enterText(find.byKey(const ValueKey('tax-ref-source')), 'Finance act 2027');
    await tester.ensureVisible(find.byKey(const ValueKey('tax-reference-save')));
    await tester.tap(find.byKey(const ValueKey('tax-reference-save')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(store.rows.last.validFrom, '2027-01-01');
    expect((store.rows.last.value as TaxPointValue).goods, 'delivery');
  });

  testWidgets('a version without a source is refused by the form', (tester) async {
    final store = _store();
    await _pump(tester, store, owner: true);
    await tester.tap(find.byKey(const ValueKey('tax-reference-rate-FR-standard')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const ValueKey('tax-ref-source')), '');
    await tester.enterText(find.byKey(const ValueKey('tax-ref-valid_from')), '2027-01-01');
    await tester.ensureVisible(find.byKey(const ValueKey('tax-reference-save')));
    await tester.tap(find.byKey(const ValueKey('tax-reference-save')));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsOneWidget);
    expect(store.rows, hasLength(1));
  });

  testWidgets('anyone but the platform owner sees no value and no add button',
      (tester) async {
    await _pump(tester, _store(), owner: false);
    expect(find.textContaining('Standard 20 %'), findsNothing);
    expect(find.byKey(const ValueKey('tax-reference-add')), findsNothing);
    expect(find.textContaining('Only the platform owner'), findsOneWidget);
  });

  testWidgets('the owner sees the bundled-copy notice when the server is away',
      (tester) async {
    final store = _store()..failWith = Exception('offline');
    await _pump(tester, store, owner: true);
    expect(find.textContaining('copy bundled with the app'), findsOneWidget);
  });
}
