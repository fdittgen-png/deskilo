// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules that spread costs over a place, without an amount, and the form of a new one that names it.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/place_seams.dart';
import '../../core/places/plan_places.dart';
import '../../core/ui/adaptive/task_surface.dart';
import '../../core/ui/open_modal.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/workspace/domain/cost_allocation_rules.dart';
import '../../features/workspace/presentation/widgets/cost_allocation_editor.dart';
import '../../features/workspace/presentation/widgets/cost_allocation_rule_form.dart';
import '../../features/workspace/providers/allocation_categories_provider.dart';
import '../../features/workspace/providers/cost_allocation_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'place_reach.dart';

/// The rules in force today that name the place, a part of it or a place it is part of. One is said by what it spreads.
final _costsSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final today = ref.watch(businessDayProvider);
  final read = ref.watch(allocationRulesProvider(workspaceId).future);
  final namesRead = ref.watch(allocationCategoriesProvider(workspaceId).future);
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, namesRead, reachRead]);
  final reach = await reachRead;
  final names = await namesRead;
  final here = [
    for (final rule in latestRevisions(await read))
      if (!rule.retired &&
          !rule.effectiveFrom.isAfter(today) &&
          !(rule.effectiveTo?.isBefore(today) ?? false) &&
          rule.weights.any((w) => reach?.meets(w.resourceId) ?? false))
        rule,
  ];
  if (here.isEmpty) return null;
  final above = reach?.around([for (final rule in here) for (final w in rule.weights) w.resourceId]);
  return PlaceUseSaid(
    text: (context) => saidAround(context, switch (here) {
      [final rule] when rule.category.isEmpty => context.l10n.allocationRuleOneLine,
      [final rule] => allocationCategoryName(context.l10n, names, rule.category),
      _ => context.l10n.placeCostRules(here.length),
    }, above),
    open: (context, _) => unawaited(
      here.length == 1
          ? _openRule(context, workspaceId, here.single)
          : showAppDialog<void>(context: context, builder: (_) => const CostAllocationRulesDialog()),
    ),
  );
}, retry: (_, _) => null, name: '_costsSaid');

/// Opens the form of [rule], or of a new one that names [place].
Future<void> _openRule(BuildContext context, String workspaceId, AllocationRule? rule, {PlaceRef? place}) => showTask<void>(
  context,
  size: TaskSize.standard,
  builder: (_) => CostAllocationRuleForm(workspaceId: workspaceId, rule: rule, place: place),
);

/// The costs spread over a place.
final PlaceUse costsHere = PlaceUse(
  said: _costsSaid.call,
  again: (ref) => ref
    ..invalidate(allocationRulesProvider)
    ..invalidate(allocationCategoriesProvider),
);

/// Spreads costs over a place with a new rule.
final PlaceUseAdd addCostsHere = PlaceUseAdd(
  name: 'costs',
  icon: Icons.pie_chart_outline,
  label: (l10n) => l10n.placeAddCosts,
  offers: (place) => place.kind != PlaceKind.unknown,
  open: (context, ref, place) async {
    final workspaceId = ref.read(currentWorkspaceProvider).value?.id;
    if (workspaceId != null) await _openRule(context, workspaceId, null, place: place.ref);
  },
);
