// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The owner's choice of what the business does first, stored and made visible: the guide, the kind's settings and the
// settings editor all read it.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/setup_status.dart';
import '../providers/local_setup_providers.dart';
import '../providers/settings_providers.dart';

/// Stores [goal] as what [workspaceId] does first, null for no goal any more, and has everything that shows it read again.
/// A refusal is thrown and changes nothing.
typedef SetupGoalChoosing = Future<void> Function(String workspaceId, SetupGoal? goal);

/// The [SetupGoalChoosing] of the open business.
final setupGoalChoosingProvider = Provider<SetupGoalChoosing>(
  (ref) => (workspaceId, goal) async {
    try {
      await ref.read(localSetupRepositoryProvider).chooseFirstGoal(workspaceId, goal);
    } finally {
      // a refused choice means that the list shown is no longer the one there is
      ref.invalidate(workspaceSetupStatusProvider(workspaceId));
    }
    ref
      // a setup that was done goes on with another goal: What needs you asks again
      ..invalidate(finishedSetupProvider)
      ..invalidate(settingsSetProvider(workspaceId))
      ..invalidate(currentSettingsProvider);
  },
);

/// The page where time is recorded, for the button of the goal "time": the one project that is open and has begun. Null when
/// there are several, which leaves the list of projects, until it is known, and without the wiring: the app reads it from the
/// projects (setup_time_page.dart), which the workspace never imports.
final setupTimePageProvider = FutureProvider.autoDispose<String?>((ref) async => null, name: 'setupTimePageProvider');
