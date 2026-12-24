// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1865 — what a recording says when the person navigates to a screen.
//
// Three answers, decided from the route PATH alone (never its query, its
// ids or anything on the screen), by the coverage manifest:
//   * an instrumented surface: say nothing here, its own seams speak;
//   * a protected surface: one "excluded step" marker with its category,
//     and nothing of its contents, ever;
//   * anything else: a visible "the recorder cannot describe this" step,
//     so an uninstrumented screen never passes for covered.

import '../../../core/navigation/routes.dart';
import '../domain/action_registry.dart';
import '../domain/coverage_manifest.dart';

/// How the recorder treats a route.
sealed class RouteTreatment {
  const RouteTreatment();
}

/// Recorded by the screen's own seams (and the generic layer).
final class Instrumented extends RouteTreatment {
  const Instrumented({this.selfOpening = false});

  /// #2142 — the screen notes its own opening, so the generic layer
  /// does not note it again.
  final bool selfOpening;
}

/// #2142 — the recorder's own screens: nothing on them is ever noted.
final class RecorderScreen extends RouteTreatment {
  const RecorderScreen();
}

/// Contents never recorded; one marker of [category].
final class Protected extends RouteTreatment {
  const Protected(this.category);
  final ProtectedSurface category;
}

/// Not instrumented: a visible manual step.
final class Unrecorded extends RouteTreatment {
  const Unrecorded();
}

/// The recorder's own screen.
const String taskRecorderRoute = '/task-recorder';

/// The task wizard: guides, recordings and tools in one place.
const String taskWizardRoute = Routes.taskWizard;

/// #4057 — the task wizard as a page of the business whose sidebar opened it.
const String businessTaskWizardRoute = '/business-task-wizard';

/// #1872 — the local task workbench.
const String taskWorkbenchRoute = '/task-workbench';

/// How the recorder treats the route at [path], from the coverage
/// manifest (domain/coverage_manifest.dart). A path no row matches is
/// a manual step: never silently covered.
RouteTreatment treatRoute(String path) {
  for (final row in routeCoverage) {
    if (!row.matches(path)) continue;
    return switch (row.status) {
      CoverageStatus.recorded => Instrumented(selfOpening: row.selfOpening),
      CoverageStatus.recorder => const RecorderScreen(),
      CoverageStatus.excluded => Protected(row.category!),
      CoverageStatus.planned => const Unrecorded(),
    };
  }
  return const Unrecorded();
}
