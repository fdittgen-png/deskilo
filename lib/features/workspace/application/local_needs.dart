// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration that was applied still asks of the person: it never carries who gives a class.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/configuration_refusal.dart';
import '../domain/local_setup.dart';
import '../providers/local_setup_providers.dart';
import '../providers/workspace_providers.dart';

/// What a business lacks that was created from a configuration: the rows that stayed out, and the choices still to be made.
typedef CreationLeftOut = ({List<ConfigurationRefusal> refused, List<LocalSlot> needs});

/// What [workspaceId] lacks, once the person created it from the configuration [templateId]; nothing without a
/// configuration. A list that cannot be read holds nothing back: the business stands by then.
Future<CreationLeftOut> whatStayedOut(WidgetRef ref, String workspaceId, String? templateId) async {
  if (templateId == null) return (refused: const <ConfigurationRefusal>[], needs: const <LocalSlot>[]);
  var refused = const <ConfigurationRefusal>[];
  try {
    refused = (await ref.read(workspaceStartProvider).leftOutOf(workspaceId)).refused;
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'what a configuration left out not read', error: e, stackTrace: st);
  }
  return (refused: refused, needs: await teachersToChoose(ref, templateId));
}

/// The classes that arrived without a teacher from the configuration [templateId]. The prices are named with what
/// stayed out, so they are not asked for twice; a list that cannot be read holds nothing back, because the
/// configuration is applied by then.
Future<List<LocalSlot>> teachersToChoose(WidgetRef ref, String templateId) async {
  try {
    final needs = await ref.read(templateLocalNeedsProvider(templateId).future);
    return [for (final s in needs) if (s.kind == LocalSlotKind.classTeacher) s];
  } on Object catch (e, st) {
    TraceLogger.instance.warn('workspace', 'local needs of a template not read', error: e, stackTrace: st);
    return const [];
  }
}
