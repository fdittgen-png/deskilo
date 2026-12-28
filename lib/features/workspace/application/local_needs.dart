// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a configuration that was applied still asks of the person: it never carries who gives a class.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/trace/trace_logger.dart';
import '../domain/local_setup.dart';
import '../providers/local_setup_providers.dart';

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
