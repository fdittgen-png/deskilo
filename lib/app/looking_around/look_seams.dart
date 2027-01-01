// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the features ask of whoever is signed in, answered for a visitor to the made-up businesses (look_workspace.dart).
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/backend/context_client_providers.dart';
import '../../features/profile/domain/personal_preferences.dart';
import '../../features/profile/providers/personal_preferences_providers.dart';
import '../../features/profile/providers/presence_providers.dart';
import '../../features/profile/providers/profile_providers.dart';
import '../../features/workspace/data/one_business_repository.dart';
import '../../features/workspace/providers/workspace_core_providers.dart';

/// The visit to [business]; what the visitor sets for themself goes to [preferences].
List<Override> lookSeams(String business, PersonalPreferencesRepository preferences) => [
  personalPreferencesRepositoryProvider.overrideWithValue(preferences),
  workspaceListRepositoryProvider.overrideWith(
    (visit) => OneBusinessRepository(visit.watch(personalClientProvider), business),
  ),
  // Nobody is here who could be seen, and nobody who could agree to anything: the made-up person did.
  presenceBootstrapProvider.overrideWith((_) {}),
  requiredPrivacyVersionProvider.overrideWith(
    (visit) => visit.watch(myProfileProvider).value?.privacyAcceptedVersion ?? '',
  ),
];
