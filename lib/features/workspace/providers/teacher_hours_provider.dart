// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The hours given per teacher in a period, read from every page of the classes held.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/bi_query.dart';
import '../domain/kpi_classes.dart';
import '../domain/kpi_contract.dart';
import '../domain/session_kpi_rows.dart';
import '../domain/teacher_hours.dart';
import '../domain/workspace_permission.dart';
import 'bi_providers.dart';
import 'bi_teacher_names.dart';
import 'kpi_providers.dart';
import 'session_rows_providers.dart';
import 'workspace_providers.dart';

/// Which hours are asked for: the business and the period.
typedef TeacherHoursQuestion = ({String workspaceId, BiPeriod period});

/// The hours of [TeacherHoursQuestion], for whoever may see people at this moment. A change of the rights, of the open
/// business or of filming asks again, and an answer still on its way from before is dropped.
final teacherHoursProvider = FutureProvider.autoDispose.family<TeacherHours, TeacherHoursQuestion>((ref, question) async {
  watchReaderRights(ref);
  final elsewhere = ref.watch(
    currentWorkspaceProvider.select((w) => w.value != null && w.value!.id != question.workspaceId),
  );
  final rights = ref.watch(myPermissionsProvider);
  final repository = ref.watch(sessionRowsRepositoryProvider);
  if (elsewhere || !rights.contains(WorkspacePermission.viewPersonalData)) {
    throw const KpiForbidden();
  }
  final names = ref.watch(biTeacherNamesShownProvider(question.workspaceId).future);
  // the pages of an answer nobody waits for any more are not read to their end
  var dropped = false;
  ref.onDispose(() => dropped = true);
  final window = biInterval(question.period);
  final rows = <SessionHeldRow>[];
  Object? after;
  do {
    final page = await repository.page(
      question.workspaceId,
      fillRateKpiId,
      from: window.from,
      to: window.to,
      after: after,
    );
    if (page.withheld) return const TeacherHours(teachers: [], withheld: true);
    rows.addAll(page.rows.whereType<SessionHeldRow>());
    after = page.next;
  } while (after != null && !dropped);
  return teacherHoursOf(rows, name: await names);
}, retry: biRetry, name: 'teacherHoursProvider');
