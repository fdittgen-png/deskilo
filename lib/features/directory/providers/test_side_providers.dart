// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which of my businesses are on their test side, so that a conversation of one keeps its mark in the list and in the
// thread.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../workspace/domain/workspace.dart';
import '../../workspace/providers/workspace_providers.dart';

/// The ids of my businesses that are test sides now, as far as my businesses are read.
final testSideIdsProvider = Provider.autoDispose<Set<String>>(
  (ref) => switch (ref.watch(myWorkspacesProvider)) {
    AsyncValue(:final value?) => {
      for (final w in value)
        if (w.isDevelopment) w.id,
    },
    _ => const {},
  },
);
