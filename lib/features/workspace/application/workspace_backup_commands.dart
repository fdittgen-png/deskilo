// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2494 — the writes and the one read the settings screen's backup tools
// ask for: the configuration section of the XML backup (#916), the
// restore (#165) and the reset (0039). The screen says what the owner
// asked for; these resolve the repositories.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/data/server_error.dart';
import '../../../core/trace/trace_logger.dart';
import '../domain/configuration_refusal.dart';
import '../domain/workspace_import.dart';
import '../domain/workspace_xml.dart';
import '../providers/workspace_import_providers.dart';
import '../providers/workspace_providers.dart';

/// The configuration tree of [workspaceId] the XML backup carries.
Future<Map<String, Object?>> exportWorkspaceConfiguration(
        WidgetRef ref, String workspaceId) =>
    ref.read(workspaceImportRepositoryProvider).exportConfiguration(workspaceId);

/// The lists that name a place of the plan: they arrive after it.
const _placeLists = ['price_rule_lines', 'price_rule_fallbacks', 'space_rental_fees'];

/// The lists of [configuration] that name a place.
Map<String, Object?> _placeListsOf(Map<String, Object?> configuration) => {
      if (configuration['tables'] case final Map<Object?, Object?> tables)
        for (final name in _placeLists)
          if (tables[name] case final List<Object?> rows) name: rows,
    };

/// [configuration] with the word that its plan arrives after it, where a
/// list of it waits for the plan.
Map<String, Object?> _beforeThePlan(Map<String, Object?> configuration) =>
    _placeListsOf(configuration).isEmpty ? configuration : {...configuration, 'plan_follows': true};

/// Applies an imported configuration tree; never refused over
/// reservations. Answers what it left out (#4028). What names a place
/// waits for [importPlaceLists], because the plan is replaced after it.
Future<List<ConfigurationRefusal>> importWorkspaceConfiguration(WidgetRef ref, String workspaceId,
        Map<String, Object?> configuration) =>
    ref
        .read(workspaceImportRepositoryProvider)
        .importConfiguration(workspaceId, _beforeThePlan(configuration));

/// What [importWorkspaceConfiguration] would leave out, without changing
/// anything.
Future<List<ConfigurationRefusal>> previewWorkspaceConfiguration(WidgetRef ref, String workspaceId,
        Map<String, Object?> configuration) =>
    ref
        .read(workspaceImportRepositoryProvider)
        .previewConfiguration(workspaceId, _beforeThePlan(configuration));

/// The prices and fees of places from [configuration], once the plan
/// stands; with the currency and country they are stated in. Answers what
/// it left out.
Future<List<ConfigurationRefusal>> importPlaceLists(WidgetRef ref, String workspaceId,
    Map<String, Object?> configuration) async {
  final business = configuration['workspace'];
  final lists = _placeListsOf(configuration);
  if (lists.isEmpty) return const [];
  return ref.read(workspaceImportRepositoryProvider).importConfiguration(workspaceId, {
    'workspace': {
      if (business is Map)
        for (final key in const ['currency_code', 'country_code'])
          if (business[key] case final Object stated) key: stated,
    },
    'tables': lists,
  });
}

/// Replaces the floor plan with the imported one. The server refuses it
/// while the space has reservations; with [keepOnReservations] (a
/// configuration already applied) that refusal keeps the plan and
/// answers true — "plan kept", not a failure. Any other failure throws.
Future<bool> importWorkspaceFloorPlan(
  WidgetRef ref,
  String workspaceId,
  WorkspaceXmlData data, {
  required bool keepOnReservations,
}) async {
  try {
    await ref
        .read(workspaceImportRepositoryProvider)
        .importFloorPlan(workspaceId, data);
    return false;
  } on Object catch (e, st) {
    final message = serverErrorMessage(e);
    if (!keepOnReservations ||
        message == null ||
        !message.contains(kWorkspaceHasReservationsError)) {
      rethrow;
    }
    TraceLogger.instance.warn(
        'workspace', 'workspace XML import: plan kept (reservations)',
        error: e, stackTrace: st);
    return true;
  }
}

/// Wipes every transaction and the floor plan, keeping settings and
/// members (0039).
Future<void> resetWorkspaceData(WidgetRef ref, String workspaceId) =>
    ref.read(workspaceRepositoryProvider).resetWorkspace(workspaceId);
