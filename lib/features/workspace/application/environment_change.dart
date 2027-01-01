// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The step of one business from a test to a real one, or back. One at a time: while a step is on its way, another press of
// any button that leads to it does nothing.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/workspace.dart';
import '../providers/sample_data_providers.dart';
import '../providers/workspace_clock_providers.dart';
import '../providers/workspace_providers.dart';

/// Whether the business [workspaceId] is just changing its kind, and the one door to changing it.
class EnvironmentChange extends Notifier<bool> {
  EnvironmentChange(this.workspaceId);

  final String workspaceId;

  @override
  bool build() => false;

  /// Runs [step], with its question, unless one is on its way.
  Future<void> once(Future<void> Function() step) async {
    if (state) return;
    state = true;
    try {
      await step();
    } finally {
      if (ref.mounted) state = false;
    }
  }

  /// Declares the business to be [environment]. Whatever is answered, the business is read again, and what the server may
  /// have refused for: a page that did not know of it yet names it from now on.
  Future<void> write(WorkspaceEnvironment environment) async {
    try {
      await ref
          .read(workspaceRepositoryProvider)
          .setWorkspaceEnvironment(workspaceId, environment);
    } finally {
      if (ref.mounted) {
        ref
          ..invalidate(currentWorkspaceProvider)
          ..invalidate(sampleDataStatusProvider(workspaceId))
          ..invalidate(workspaceClockProvider(workspaceId));
      }
    }
  }
}

final environmentChangeProvider =
    NotifierProvider.family<EnvironmentChange, bool, String>(
      EnvironmentChange.new,
      name: 'environmentChangeProvider',
    );
