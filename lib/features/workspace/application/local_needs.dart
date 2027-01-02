// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration that was applied still asks of the person: who gives a class, the prices, and
// what its first goal misses.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/routes.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/configuration_refusal.dart';
import '../domain/known_business_kind.dart';
import '../domain/local_setup.dart';
import '../domain/setup_guide_plan.dart';
import '../domain/setup_status.dart';
import '../providers/local_setup_providers.dart';
import '../providers/workspace_providers.dart';

/// What a business lacks that was set up from a configuration: the rows that stayed out, and what is still to be done. With
/// neither, the first goal it is [ready] for; null where that is not known.
typedef CreationLeftOut = ({List<ConfigurationRefusal> refused, List<LocalSlot> needs, SetupGoal? ready});

/// The kinds whose first goal is an invoice: it needs a customer, whom no configuration brings.
const _needsCustomer = {KnownBusinessKind.shop, KnownBusinessKind.service, KnownBusinessKind.freelancer};

/// What [workspaceId] lacks, once the person [created] it, as that kind, from the configuration [templateId]; nothing
/// without a configuration. A list that cannot be read holds nothing back: the business stands by then.
Future<CreationLeftOut> whatStayedOut(WidgetRef ref, String workspaceId, String? templateId, {KnownBusinessKind? created}) async {
  if (templateId == null) return (refused: const <ConfigurationRefusal>[], needs: const <LocalSlot>[], ready: null);
  var refused = const <ConfigurationRefusal>[];
  try {
    refused = (await ref.read(workspaceStartProvider).leftOutOf(workspaceId)).refused;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'what a configuration left out not read', error: e, stackTrace: st);
  }
  final left = await stillToDo(ref, workspaceId, templateId, created: created);
  return (refused: refused, needs: left.needs, ready: refused.isEmpty ? left.ready : null);
}

/// What is still to be done in [workspaceId] after the configuration [templateId] arrived there: who gives what it brought
/// and the prices to set, where [choices] of them were taken, and the one piece the setup misses for the first goal.
Future<({List<LocalSlot> needs, SetupGoal? ready})> stillToDo(
  WidgetRef ref,
  String workspaceId,
  String templateId, {
  bool choices = true,
  KnownBusinessKind? created,
}) async {
  // read before the first wait: the page may be gone afterwards
  final setup = ref.read(localSetupRepositoryProvider);
  final chosen = choices ? await _choicesToMake(ref, templateId) : const <LocalSlot>[];
  SetupStatus? status;
  try {
    status = await setup.setupStatus(workspaceId);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'the setup after a configuration not read', error: e, stackTrace: st);
  }
  final goal = status?.firstGoal;
  final answer = goal?.can;
  final missing = answer is SetupGoalLacks ? answer.piece : null;
  final pieces = {
    if (_needsCustomer.contains(created)) SetupGoalPiece.noCustomer,
    if (missing != null && !_saidBy(chosen, missing)) missing,
  };
  final needs = [
    ...chosen,
    for (final piece in pieces) LocalSlot.goalPiece(piece, route: _routeOf(piece, status)),
  ];
  // ready is what the guide behind calls ready: no step before the goal is left
  final ready = status != null && SetupGuidePlan.of(status).ready;
  return (needs: needs, ready: ready && needs.isEmpty && answer is SetupGoalCan ? goal!.goal : null);
}

/// Whether [chosen] already names what [piece] asks for.
bool _saidBy(List<LocalSlot> chosen, SetupGoalPiece piece) => switch (piece) {
  SetupGoalPiece.noTeacher || SetupGoalPiece.nobodyOffers => chosen.any((s) => s.kind == LocalSlotKind.classTeacher),
  SetupGoalPiece.noPrice => chosen.any((s) => s.kind == LocalSlotKind.prices),
  _ => false,
};

/// The page where [piece] is made: that of its step in [status], and the setup guide where no step makes it.
String _routeOf(SetupGoalPiece piece, SetupStatus? status) => switch (piece) {
  SetupGoalPiece.noCustomer => Routes.moneyCustomers,
  SetupGoalPiece.noProject || SetupGoalPiece.noOpenProject => Routes.moneyProjects,
  _ => status?.steps.where((s) => s.step == piece.step?.wire).firstOrNull?.route ?? Routes.setup,
};

/// The choices the configuration [templateId] leaves to the business: who gives its classes and appointments, and the
/// prices it does not state. Prices in another currency are named with what stayed out, so they are not asked for twice.
/// A list that cannot be read holds nothing back, because the configuration is applied by then.
Future<List<LocalSlot>> _choicesToMake(WidgetRef ref, String templateId) async {
  try {
    final needs = await ref.read(templateLocalNeedsProvider(templateId).future);
    return [
      for (final s in needs)
        if (s.kind == LocalSlotKind.classTeacher || s.kind == LocalSlotKind.prices && s.currency.isEmpty) s,
    ];
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'local needs of a template not read', error: e, stackTrace: st);
    return const [];
  }
}
