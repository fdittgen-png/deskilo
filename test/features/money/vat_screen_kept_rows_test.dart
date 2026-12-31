// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The VAT rate editor against rates kept the way the server keeps them:
// `set_vat_rates` updates the ids it is given, takes a rate without an id for
// the row of the same name, percentage and category that has no end, or
// inserts one, and switches off (never deletes) the rows it was not given;
// the read answers every row, switched off or not. The invariant: the
// editor lists the rates in use, a Save never switches a removed rate back
// on, one that is added again is the row it was, and after a Save the editor
// holds what the server now holds, ids included, so a second Save changes
// nothing.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

class _ServerRates extends DemoTaxReporting {
  _ServerRates(this._money) : super(_money);

  final _Money _money;

  @override
  Future<List<VatRate>> fetchVatRates(String workspaceId) async {
    if (_money.readFails) throw StateError('no answer');
    return [..._money.vatRates]..sort((a, b) {
      final byPercent = b.percent.compareTo(a.percent);
      return byPercent != 0 ? byPercent : a.id.compareTo(b.id);
    });
  }

  @override
  Future<void> setVatRates(String workspaceId, List<VatRate> rates) async {
    if (rates.isNotEmpty && rates.where((r) => r.isDefault).length != 1) {
      throw StateError('exactly one rate must be the default');
    }
    final rows = {for (final r in _money.vatRates) r.id: r};
    final named = {for (final r in rates) r.id};
    final kept = <String>{};
    for (final rate in rates) {
      final again = rate.id.isNotEmpty || rate.supersedesId.isNotEmpty || rate.validTo != null
          ? null
          : rows.values.where((r) => !named.contains(r.id) && !kept.contains(r.id) && r.validTo == null &&
              (r.label, r.percent, r.category) == (rate.label, rate.percent, rate.category)).firstOrNull;
      final id = again?.id ?? (rate.id.isEmpty ? 'new-${++_money.inserts}' : rate.id);
      rows[id] = VatRate(
        id: id,
        label: rate.label,
        percent: rate.percent,
        category: rate.category,
        isDefault: rate.isDefault,
        active: rate.active,
        groupKey: rate.groupKey,
        outsideBase: rate.outsideBase,
        exemptionReason: rate.exemptionReason,
        validFrom: rate.validFrom,
        validTo: rate.validTo,
        supersedesId: rate.supersedesId,
      );
      kept.add(id);
    }
    _money.vatRates = [
      for (final r in rows.values)
        if (kept.contains(r.id))
          r
        else
          r.copyWith(active: false, isDefault: false),
    ];
  }
}

class _Money extends DemoMoney {
  _Money([List<VatRate> rates = const []]) {
    vatRates = rates;
  }

  int inserts = 0;
  bool readFails = false;

  late final _rates = _ServerRates(this);

  @override
  DemoTaxReporting get taxReporting => _rates;

  Iterable<VatRate> get inUse => vatRates.where((r) => r.active);
}

const _two = [
  VatRate(id: 'vat-1', label: 'Standard', percent: 19, isDefault: true),
  VatRate(id: 'vat-2', label: 'Reduced', percent: 7),
];

Future<void> _open(
  WidgetTester tester,
  _Money money, {
  Map<String, bool> flags = const {},
}) async {
  await tester.binding.setSurfaceSize(const Size(900, 1600));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        money: money,
        workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: flags),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await _push(tester);
}

Future<void> _push(WidgetTester tester) async {
  final context = tester.element(find.byType(Scaffold).first);
  unawaited(GoRouter.of(context).push('/vat'));
  await tester.pumpAndSettle();
}

/// Presses Save and waits until its notice has left: the notice lies over
/// the button, and the next press must reach the button.
Future<void> _save(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('vat-save')));
  await tester.pumpAndSettle();
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

Future<void> _addStandard(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('vat-add-rate')));
  await tester.pumpAndSettle();
  await tester.enterText(
    find.byKey(const ValueKey('vat-rate-label-0')),
    'Standard',
  );
  await tester.enterText(find.byKey(const ValueKey('vat-rate-percent-0')), '19');
  await tester.pump();
}

void main() {
  // A press that lands beside its button would prove nothing here.
  setUp(() => WidgetController.hitTestWarningShouldBeFatal = true);
  tearDown(() => WidgetController.hitTestWarningShouldBeFatal = false);

  testWidgets('a removed rate is not listed on the next visit, and the next '
      'Save leaves it switched off', (tester) async {
    final money = _Money(_two);
    await _open(tester, money);

    await tester.tap(find.byKey(const ValueKey('vat-rate-remove-1')));
    await tester.pumpAndSettle();
    await _save(tester);
    expect(money.inUse.map((r) => r.id), ['vat-1']);
    expect(money.vatRates, hasLength(2),
        reason: 'the server keeps the removed rate, switched off');

    await tester.pageBack();
    await tester.pumpAndSettle();
    await _push(tester);
    final listed = find.byKey(const ValueKey('vat-rate-label-1')).evaluate();
    await _save(tester);

    expect(money.inUse.map((r) => r.id), ['vat-1'],
        reason: 'a Save of what is listed never switches a removed rate on');
    expect(listed, isEmpty, reason: 'a removed rate is not a rate in use');
    expect(find.byKey(const ValueKey('vat-rate-label-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-rate-label-1')), findsNothing);
  });

  testWidgets('a rate added in this visit is one rate after a second Save',
      (tester) async {
    final money = _Money();
    await _open(tester, money);

    await _addStandard(tester);
    await _save(tester);
    expect(money.inUse.map((r) => r.label), ['Standard']);

    await _save(tester);

    expect(money.inserts, 1, reason: 'the second Save names the saved rate');
    expect(money.vatRates.map((r) => r.id), ['new-1']);
    expect(money.vatRates.single.isDefault, isTrue);
  });

  testWidgets('all rates are removed and the usual ones put back with the button: '
      'each is the row it was, and one is the default', (tester) async {
    final money = _Money();
    await _open(tester, money);
    final seed = find.byKey(const ValueKey('vat-seed'));
    await tester.tap(seed);
    await tester.pumpAndSettle();
    await _save(tester);
    final before = {for (final r in money.inUse) r.id: (r.label, r.isDefault)};
    expect(before.length, greaterThan(1));

    for (final _ in before.keys) {
      await tester.tap(find.byKey(const ValueKey('vat-rate-remove-0')));
      await tester.pumpAndSettle();
    }
    await _save(tester);
    expect(money.inUse, isEmpty);
    await tester.tap(seed);
    await tester.pumpAndSettle();
    await _save(tester);

    expect({for (final r in money.inUse) r.id: (r.label, r.isDefault)}, before);
    expect(money.vatRates, hasLength(before.length), reason: 'each rate stands once');
    expect(money.vatRates.where((r) => r.isDefault), hasLength(1));
  });

  testWidgets('a rate added and saved in this visit can be changed by law at '
      'once', (tester) async {
    final money = _Money();
    await _open(tester, money, flags: const {'vatRateHistory': true});

    await _addStandard(tester);
    await _save(tester);

    await tester.tap(find.byKey(const ValueKey('vat-rate-law-0')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('vat-law-percent')), findsOneWidget,
        reason: 'the saved rate has its identity: nothing asks to save first');
  });

  testWidgets('when the read after a Save fails, the editor says so instead '
      'of offering the rates of before, and Try again shows the saved ones',
      (tester) async {
    final money = _Money();
    await _open(tester, money);

    await _addStandard(tester);
    money.readFails = true;
    await _save(tester);

    expect(money.inUse.map((r) => r.id), ['new-1']);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.byKey(const ValueKey('vat-save')), findsNothing,
        reason: 'a Save of the rates of before would insert the rate again');

    money.readFails = false;
    await tester.tap(find.byKey(const ValueKey('inline-banner-action')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('vat-rate-label-0')), findsOneWidget);
    await _save(tester);
    expect(money.inserts, 1);
  });
}
