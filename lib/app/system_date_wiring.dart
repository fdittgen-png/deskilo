// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The chosen date of a test business reaches the whole app: composed here, because the clock in core knows no features.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../core/time/clock.dart';
import '../features/workspace/domain/workspace.dart';
import '../features/workspace/providers/workspace_clock_providers.dart';
import '../features/workspace/providers/workspace_providers.dart';

/// Puts the date of the selected business, and the one of each business of a line in Me, in a scope's overrides (main.dart, the Demo).
/// A business that is still loading has no date, so the date of the one before it is never left standing.
final List<Override> systemDateFromApp = [
  businessMomentProvider.overrideWith((ref) {
    final id = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
    final heard = id == null ? null : ref.watch(workspaceClockProvider(id)).value;
    return heard == null ? null : businessMomentOf(heard.clock, heard.heard);
  }),
  clockOfProvider.overrideWith((ref, workspaceId) {
    final real = ref.watch(realClockProvider), heard = ref.watch(workspaceClockProvider(workspaceId)).value;
    final moment = heard == null ? null : businessMomentOf(heard.clock, heard.heard);
    return moment == null ? real : ChosenClock(moment, real);
  }),
  datedBusinessesProvider.overrideWith((ref) {
    // empty-ok: while the businesses are not read no line of theirs is shown, and the page says that they are missing
    final tests = ref.watch(myWorkspacesProvider.select((all) => [for (final w in all.value ?? const <Workspace>[]) if (w.isDevelopment) w.id].join(' ')));
    final dated = {
      for (final id in tests.split(' '))
        if (id.isNotEmpty)
          if (ref.watch(workspaceClockProvider(id)).value case final heard?) id: ?businessMomentOf(heard.clock, heard.heard),
    };
    return dated.isEmpty ? const {} : dated;
  }),
];
