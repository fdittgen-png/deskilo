// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places a shared cost is spread over: ticked in the tree of the plan, each with its weight. An existing rule opens with
// its places and weights, and what is saved is what the rule held before the tree.
import 'dart:async';

import 'package:deskilo/core/places/plan_places_provider.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation.dart';
import 'package:deskilo/features/workspace/domain/cost_allocation_rules.dart';
import 'package:deskilo/features/workspace/presentation/widgets/cost_allocation_rule_form.dart';
import 'package:deskilo/features/workspace/providers/cost_allocation_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/plan_places.dart';

final _en = lookupAppLocalizations(const Locale('en'));

Finder _key(String k) => find.byKey(ValueKey(k));

/// A rule for the cleaning that spreads by [weights].
AllocationRule _rule(List<AllocationWeight> weights) => AllocationRule(
  ruleId: 'r-1',
  revision: 1,
  category: '',
  purchaseLineId: 'line-1',
  effectiveFrom: DateTime(2026, 5),
  effectiveTo: null,
  basis: 'Floor area',
  weights: weights,
  retired: false,
);

AllocationWeight _w(String kind, String id, int weight) =>
    AllocationWeight(resourceKind: kind, resourceId: id, weight: weight);

/// Keeps what is saved.
class _Saves implements CostAllocationRepository {
  final drafts = <AllocationRuleDraft>[];

  @override
  Future<AllocationRule> save(
    String workspaceId, {
    required String? ruleId,
    required int expectedRevision,
    required AllocationRuleDraft draft,
    required String requestId,
  }) async {
    drafts.add(draft);
    return _rule(draft.weights);
  }

  @override
  Object? noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The form of [rule] over the places [places] gives; the drafts it saves are in the list returned.
Future<List<AllocationRuleDraft>> _pump(WidgetTester tester, Override places, AllocationRule rule) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final saves = _Saves();
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(),
        places,
        costAllocationRepositoryProvider.overrideWithValue(saves),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(),
      ),
    ),
  );
  unawaited(
    tester.state<NavigatorState>(find.byType(Navigator)).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: CostAllocationRuleForm(workspaceId: 'ws-1', rule: rule)),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return saves.drafts;
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pump();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// What the weight field of [key] holds.
String _weight(WidgetTester tester, String key) => tester
    .widget<EditableText>(find.descendant(of: _key('allocation-weight-$key'), matching: find.byType(EditableText)))
    .controller
    .text;

/// The weights of [draft] as "kind id weight".
Set<String> _sent(AllocationRuleDraft draft) => {
  for (final w in draft.weights) '${w.resourceKind} ${w.resourceId} ${w.weight}',
};

void main() {
  testWidgets('an existing rule opens with its places ticked and its weights filled, and is saved as it was', (tester) async {
    final saved = await _pump(
      tester,
      planPlacesOfTest(oneSite),
      _rule([_w('level', 'l-first', 2), _w('desk', 'd-big', 3), _w('seat', 'st-1', 1)]),
    );
    expect(tester.widget<CheckboxListTile>(
      find.descendant(of: _key('allocation-place-desk-d-big'), matching: find.byType(CheckboxListTile))).value, isTrue);
    expect(
      [_weight(tester, 'level-l-first'), _weight(tester, 'desk-d-big'), _weight(tester, 'seat-st-1')],
      ['2', '3', '1'],
    );
    expect(_key('allocation-weight-office-o-studio'), findsNothing);
    expect(find.text('Ground floor › Studio › Big table'), findsOneWidget);
    await _tap(tester, 'allocation-save');
    expect(_sent(saved.single), {'level l-first 2', 'desk d-big 3', 'seat st-1 1'});
  });

  testWidgets('a place and one inside it both have a weight; a place taken off has none', (tester) async {
    final saved = await _pump(tester, planPlacesOfTest(oneSite), _rule([_w('level', 'l-first', 2), _w('desk', 'd-big', 3)]));
    await _tap(tester, 'allocation-place-office-o-studio');
    await tester.enterText(_key('allocation-weight-office-o-studio'), '5');
    await _tap(tester, 'allocation-place-level-l-first');
    expect(_key('allocation-weight-level-l-first'), findsNothing);
    await _tap(tester, 'allocation-save');
    expect(_sent(saved.single), {'desk d-big 3', 'office o-studio 5'});
  });

  testWidgets('a site is chosen like any place, with where its share goes under it, and is saved', (tester) async {
    final saved = await _pump(tester, planPlacesOfTest(oneSite), _rule([_w('desk', 'd-big', 3)]));
    expect(find.text(_en.allocationRuleSiteShare), findsNothing);
    await _tap(tester, 'allocation-place-site-s-harbour');
    expect(find.text(_en.allocationRuleSiteShare), findsOneWidget);
    await tester.enterText(_key('allocation-weight-site-s-harbour'), '2');
    await _tap(tester, 'allocation-save');
    expect(_sent(saved.single), {'desk d-big 3', 'site s-harbour 2'});
  });

  testWidgets('a place that left the plan keeps its weight until it is taken off', (tester) async {
    final saved = await _pump(tester, planPlacesOfTest(oneSite), _rule([_w('office', 'o-old', 4), _w('desk', 'd-big', 3)]));
    expect(find.text(_en.placeOffPlan), findsOneWidget);
    expect(_weight(tester, 'office-o-old'), '4');
    await _tap(tester, 'allocation-save');
    expect(_sent(saved.single), {'office o-old 4', 'desk d-big 3'});
  });

  testWidgets('a failed read of the plan is said with Try again and loses no weight', (tester) async {
    final saved = await _pump(
      tester,
      planPlacesProvider.overrideWith((ref) async => throw StateError('no answer')),
      _rule([_w('desk', 'd-big', 3)]),
    );
    expect(_key('read-failure'), findsOneWidget);
    await _tap(tester, 'allocation-save');
    expect(_sent(saved.single), {'desk d-big 3'});
  });
}
