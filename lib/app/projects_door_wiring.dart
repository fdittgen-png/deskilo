// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects doors a scope answers itself (the Demo's, in memory), composed
// where the app is assembled: the scope hands its doors, the app knows the
// projects and Money providers they need.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/domain/purchase.dart';
import '../features/money/domain/standalone_invoice.dart';
import '../features/money/providers/purchase_providers.dart';
import '../features/money/providers/standalone_invoice_providers.dart';
import '../features/projects/providers/project_milestone_providers.dart';
import '../features/projects/providers/project_providers.dart';
import '../features/projects/providers/project_schedule_providers.dart';

/// Overrides the projects door with [door], given Money's sales and
/// purchase commands, read when the door needs them, and the ref of the container it answers, and the door of their
/// schedules and of their milestones with [schedules] and [milestones], given that one.
List<Override> projectsDoorFromApp(
  ProjectCommand Function(
    StandaloneInvoiceCommands Function() sales,
    PurchaseRepository Function() purchases,
    Ref ref,
  )
  door, {
  required ProjectCommand Function(ProjectCommand projects) schedules,
  required ProjectCommand Function(ProjectCommand projects) milestones,
}) => [
  projectCommandProvider.overrideWith(
    (ref) => door(
      () => ref.read(standaloneInvoiceCommandsProvider),
      () => ref.read(purchaseRepositoryProvider),
      ref,
    ),
  ),
  projectScheduleCommandProvider.overrideWith((ref) => schedules(ref.watch(projectCommandProvider))),
  projectMilestoneCommandProvider.overrideWith((ref) => milestones(ref.watch(projectCommandProvider))),
];
