// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A lease recorded in one flow: three steps to a running lease or a draft, a draft opened again, a second call that fails,
// a place that is refused, and what never closes the form.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/premises_lease_repository.dart';
import 'package:deskilo/core/demo/data/purchases/demo_purchase_rules.dart' show demoRefused;
import 'package:deskilo/core/places/plan_places.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/application/lease_commands.dart';
import 'package:deskilo/features/money/application/lease_sending.dart';
import 'package:deskilo/features/money/domain/lease_entries.dart';
import 'package:deskilo/features/money/domain/premises_lease.dart';
import 'package:deskilo/features/money/presentation/widgets/lease_date_button.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_flow.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_places.dart';
import 'package:deskilo/features/money/presentation/widgets/premises_lease_sheet.dart';
import 'package:deskilo/features/money/providers/business_day_provider.dart';
import 'package:deskilo/features/money/providers/premises_lease_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/plan_places.dart';

final _today = DateTime(2026, 10, 18);

/// The leases in memory, whose next amount or next save can fail, and which counts the ids it was sent.
class _Leases extends FakePremisesLeaseRepository {
  _Leases([super.leases]);

  Object? termFails;
  bool loseSaveAnswer = false;
  final saves = <String>[];
  final terms = <String>[];

  @override
  Future<PremisesLease> saveLease(String workspaceId, LeaseDraft draft) async {
    saves.add(draft.requestId);
    final saved = await super.saveLease(workspaceId, draft);
    if (loseSaveAnswer) {
      loseSaveAnswer = false;
      throw StateError('no answer');
    }
    return saved;
  }

  @override
  Future<PremisesLease> addTerm(String workspaceId, LeaseTermCommand command) async {
    terms.add(command.requestId);
    if (termFails case final failure?) {
      termFails = null;
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    return super.addTerm(workspaceId, command);
  }
}

Finder _k(String key) => find.byKey(ValueKey(key));

/// Shows the list of [repo] with the places of [plan], in a window of [size].
Future<void> _list(WidgetTester tester, _Leases repo, {PlanPlaces? plan, Size size = const Size(800, 1800)}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (plan != null) repo.plan = () => plan;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        premisesLeaseRepositoryProvider.overrideWithValue(repo),
        planPlacesOfTest(plan),
        clockProvider.overrideWithValue(FixedClock(_today)), realClockProvider.overrideWithValue(FixedClock(_today)),
        businessDayProvider.overrideWithValue(_today),
        suppliersProvider.overrideWith((ref, ws) async => const [Supplier(id: 'sup-1', number: '1', name: 'Landlord')]),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: PremisesLeaseView(workspaceId: 'ws', currencyCode: 'EUR', canManage: true)),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Presses [at] once the page has come to rest, brought into view first.
Future<void> _tap(WidgetTester tester, Finder at) async {
  await tester.pumpAndSettle();
  await tester.ensureVisible(at);
  await tester.pumpAndSettle();
  await tester.tap(at);
  await tester.pumpAndSettle();
}

/// Fills the first step of a new lease and goes on to the places.
Future<void> _toPlaces(WidgetTester tester) async {
  await _tap(tester, _k('lease-add'));
  await _tap(tester, _k('lease-lessor'));
  await tester.tap(find.text('Landlord').last);
  await tester.pumpAndSettle();
  await tester.enterText(_k('lease-premises'), '12 rue des Halles');
  await _tap(tester, _k('wizard-next'));
}

/// Takes today as the start and types the first amount.
Future<void> _start(WidgetTester tester, {String amount = '1000'}) async {
  await _tap(tester, _k('lease-starts'));
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  await tester.enterText(_k('lease-amount'), amount);
  await tester.pumpAndSettle();
}

Finder _place(PlaceRef ref) => _k('lease-place-${ref.kind}-${ref.id}');

void main() {
  testWidgets('three steps end in a running lease with its places, and the start opens on today', (tester) async {
    final repo = _Leases();
    await _list(tester, repo, plan: oneSite);
    await _toPlaces(tester);
    expect(_k('lease-no-places'), findsOneWidget);
    expect(_k('lease-save-draft'), findsNothing, reason: 'the server takes no draft without a start');
    await _tap(tester, _place(firstFloor));
    await _tap(tester, _k('wizard-next'));
    await _start(tester);
    expect(_k('lease-period-2'), findsOneWidget);
    expect(find.textContaining('1,000.00'), findsNWidgets(3));
    await _tap(tester, _k('lease-activate'));

    final lease = repo.leases.single;
    expect((lease.status, lease.startsOn), (LeaseStatus.active, _today));
    expect(lease.places.single.ref, firstFloor);
    expect((lease.terms.single.amountCents, lease.terms.single.effectiveFrom), (100000, _today));
    expect(find.text('The lease is running.'), findsOneWidget);
    expect(find.text('Harbour › First floor'), findsOneWidget, reason: 'its card names the place');
  });

  testWidgets('a draft opened again shows all that was typed, and activating opens its last step', (tester) async {
    final repo = _Leases();
    await _list(tester, repo, plan: oneSite);
    await _toPlaces(tester);
    await _tap(tester, _place(firstFloor));
    await _tap(tester, _k('wizard-next'));
    await _start(tester, amount: '750');
    await _tap(tester, _k('lease-save-draft'));
    expect(find.text('The draft is saved.'), findsOneWidget);
    // the notice stands over the foot of the page for a while
    await tester.pump(const Duration(seconds: 5));
    final draft = repo.leases.single;
    expect((draft.status, draft.firstAmountCents, draft.places.length), (LeaseStatus.draft, 75000, 1));

    await _tap(tester, _k('lease-edit-${draft.id}'));
    expect(find.text('12 rue des Halles'), findsWidgets);
    await _tap(tester, _k('wizard-next'));
    expect(_place(firstFloor), findsOneWidget);
    expect(_k('lease-no-places'), findsNothing);
    await _tap(tester, _k('lease-cancel'));
    await _tap(tester, _k('lease-term-add-${draft.id}'));
    expect(tester.widget<EditableText>(find.descendant(of: _k('lease-amount'), matching: find.byType(EditableText))).controller.text, startsWith('750'));
    await _tap(tester, _k('lease-activate'));
    expect(repo.leases.single.status, LeaseStatus.active);
  });

  testWidgets('when the amount fails the draft stands, and trying again makes no second lease', (tester) async {
    final repo = _Leases()..termFails = StateError('the line dropped');
    await _list(tester, repo);
    await _toPlaces(tester);
    await _tap(tester, _k('wizard-next'));
    await _start(tester);
    await _tap(tester, _k('lease-activate'));
    expect(find.textContaining('saved as a draft. It is not running yet'), findsOneWidget);
    expect(repo.leases.single.status, LeaseStatus.draft);
    await _tap(tester, _k('lease-activate'));
    expect(repo.leases.single.status, LeaseStatus.active);
    expect((repo.saves.length, repo.terms.toSet().length), (1, 1), reason: 'the same entries go under the same id');
  });

  testWidgets('the flow opens at the step it is asked for, with its day, and at the places', (tester) async {
    await _list(tester, _Leases(), plan: oneSite);
    final context = tester.element(find.byType(PremisesLeaseView));
    unawaited(showLeaseFlow(context, 'ws', currencyCode: 'EUR', at: LeaseStep.start));
    await tester.pumpAndSettle();
    expect(find.byType(LeaseDateButton), findsOneWidget);
    await _tap(tester, _k('wizard-back'));
    expect(find.byType(LeasePlacesFields), findsOneWidget);
  });

  testWidgets('a fixed term that ends before the start is said at the days and closes nothing', (tester) async {
    final repo = _Leases([
      PremisesLease(
        id: 'l1', revision: 1, supplierId: 'sup-1', supplierName: 'Landlord', premises: 'Old mill',
        startsOn: DateTime(2026, 3), fixedUntil: DateTime(2025, 3), status: LeaseStatus.draft),
    ]);
    await _list(tester, repo);
    await _tap(tester, _k('lease-edit-l1'));
    expect(_k('lease-save-draft'), findsNothing);
    await _tap(tester, _k('wizard-next'));
    await _tap(tester, _k('wizard-next'));
    await _tap(tester, _k('lease-activate'));
    expect(find.textContaining('ends before the lease starts'), findsOneWidget);
    expect(repo.saves, isEmpty);
  });

  for (final (reason, more, words) in [
    ('part_of', {'place': {'name': 'Desk'}, 'other': {'name': 'Hall'}}, 'Desk is part of Hall'),
    ('twice', {'place': {'name': 'Desk'}, 'other': {'name': 'Desk'}}, 'Desk is named twice'),
    ('covered', {'place': {'name': 'Desk'}, 'lease': {'premises': 'Old mill'}, 'from': '2026-10-18', 'to': null},
      'Desk is covered by the lease “Old mill” from'),
    ('before_start', {'name': 'Desk', 'starts_on': '2026-10-18'}, 'Desk cannot be covered before'),
    ('before_from', {'name': 'Desk', 'from': '2026-10-18'}, 'The last day of Desk'),
    ('unknown', {'kind': 'desk', 'id': 'x'}, 'no longer on the plan. Choose the places again'),
  ]) {
    testWidgets('a place refused as $reason is said in words at the places', (tester) async {
      final repo = _Leases()..termFails = demoRefused(DkCode.dkg11, 'refused', {'field': 'places', 'reason': reason, ...more});
      await _list(tester, repo);
      await _toPlaces(tester);
      await _tap(tester, _k('wizard-next'));
      await _start(tester);
      await _tap(tester, _k('lease-activate'));
      expect(find.textContaining(words), findsOneWidget);
      expect(_k('lease-no-places'), findsOneWidget, reason: 'the flow is back at the places');
    });
  }

  testWidgets('a narrow phone with large text and the keyboard open reaches every step and its ends', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final repo = _Leases();
    await _list(tester, repo, plan: oneSite, size: const Size(320, 640));
    await _toPlaces(tester);
    await _tap(tester, _k('wizard-next'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    await tester.pumpAndSettle();
    await _start(tester);
    await _tap(tester, _k('lease-activate'));
    expect(tester.takeException(), isNull);
    expect(repo.leases.single.status, LeaseStatus.active);
  });

  testWidgets('a running lease takes a new place from today, and one that leaves is asked for its last day', (tester) async {
    final repo = _Leases([
      PremisesLease(
        id: 'l1', revision: 1, supplierId: 'sup-1', supplierName: 'Landlord', premises: 'Old mill',
        startsOn: DateTime(2026, 3), status: LeaseStatus.active,
        places: [LeasePlace(kind: 'level', id: 'l-ground', name: 'Ground floor', path: const ['Ground floor'], from: DateTime(2026, 3))]),
    ]);
    await _list(tester, repo, plan: oneSite);
    await _tap(tester, _k('lease-edit-l1'));
    await _tap(tester, _place(firstFloor));
    await _tap(tester, _place(groundFloor));
    expect(_k('lease-place-last-l-ground'), findsOneWidget, reason: 'its last day can be changed');
    await _tap(tester, _k('lease-save'));
    expect(
      {for (final p in repo.leases.single.places) p.id: (p.from, p.to)},
      {'l-ground': (DateTime(2026, 3), _today), 'l-first': (_today, null)},
    );
  });

  testWidgets('a floor taken for one of its rooms begins the day after the room has left', (tester) async {
    final repo = _Leases([
      PremisesLease(
        id: 'l1', revision: 1, supplierId: 'sup-1', supplierName: 'Landlord', premises: 'Old mill',
        startsOn: DateTime(2026, 3), status: LeaseStatus.active,
        places: [LeasePlace(kind: 'office', id: 'o-studio', name: 'Studio', path: const ['Studio'], from: DateTime(2026, 3))]),
    ]);
    await _list(tester, repo, plan: oneSite);
    await _tap(tester, _k('lease-edit-l1'));
    await _tap(tester, _place(groundFloor));
    await _tap(tester, _k('lease-save'));
    expect(
      {for (final p in repo.leases.single.places) p.id: (p.from, p.to)},
      {'o-studio': (DateTime(2026, 3), _today), 'l-ground': (DateTime(2026, 10, 19), null)},
    );
  });

  testWidgets('the page says a place that left the plan, and one with days of its own', (tester) async {
    final repo = _Leases([
      PremisesLease(
        id: 'l1', revision: 1, supplierId: 'sup-1', supplierName: 'Landlord', premises: 'Old mill',
        startsOn: DateTime(2026, 3), status: LeaseStatus.active,
        places: [
          LeasePlace(kind: 'office', id: 'gone', from: DateTime(2026, 3)),
          LeasePlace(kind: 'level', id: 'l-first', name: 'First', path: const ['Harbour', 'First'], from: DateTime(2026, 5)),
        ]),
    ]);
    await _list(tester, repo);
    expect(find.text('A place that is no longer on the plan'), findsOneWidget);
    expect(find.textContaining('Harbour › First, from '), findsOneWidget);
  });

  test('a lost answer and changed entries never make a second lease', () async {
    final repo = _Leases()..loseSaveAnswer = true;
    final sending = LeaseSending(LeaseCommands(repo), 'ws');
    LeaseDraft draft(String premises) =>
        LeaseDraft(supplierId: 'sup-1', premises: premises, startsOn: _today, first: (cents: 1, everyMonths: 1), requestId: '');
    await expectLater(sending.save(draft('Mill')), throwsStateError);
    await sending.save(draft('Old mill'));
    expect(repo.leases.single.premises, 'Old mill');
  });
}
