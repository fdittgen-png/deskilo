// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the features ask of whoever is signed in, answered for a visitor to the made-up businesses (look_workspace.dart).
import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart' show WidgetRef;
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../core/backend/context_client_providers.dart';
import '../../features/profile/domain/personal_preferences.dart';
import '../../features/profile/providers/personal_appearance_providers.dart';
import '../../features/profile/providers/personal_preferences_providers.dart';
import '../../features/profile/providers/presence_providers.dart';
import '../../features/profile/providers/profile_providers.dart';
import '../../features/workspace/data/one_business_repository.dart';
import '../../features/workspace/providers/workspace_clock_providers.dart' show clockHeaderProvider;
import '../../features/workspace/providers/workspace_core_providers.dart';

/// The language and the theme the person's own app is shown in, for a visit to begin in the same; null where the device decides.
({String? language, String? theme}) ownAppearance(WidgetRef ref) => (
  language: ref.read(personalLocaleProvider)?.languageCode,
  theme: switch (ref.read(personalThemeProvider)) {
    ThemeMode.light => 'light',
    ThemeMode.dark => 'dark',
    _ => null,
  },
);

/// The visit to [business]; what the visitor sets for themself goes to [preferences].
List<Override> lookSeams(String business, PersonalPreferencesRepository preferences) => [
  personalPreferencesRepositoryProvider.overrideWithValue(preferences),
  workspaceListRepositoryProvider.overrideWith(
    (visit) => OneBusinessRepository(visit.watch(personalClientProvider), business),
  ),
  // The dates of test businesses that the person's own calls are checked against are theirs alone; a visitor's calls carry none.
  clockHeaderProvider.overrideWithValue(null),
  // Nobody is here who could be seen, and nobody who could agree to anything: the made-up person did.
  presenceBootstrapProvider.overrideWith((_) {}),
  requiredPrivacyVersionProvider.overrideWith(
    (visit) => visit.watch(myProfileProvider).value?.privacyAcceptedVersion ?? '',
  ),
];
