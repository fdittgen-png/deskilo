// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3550 — the kinds of business, and the workspace's own.
import 'package:flutter_riverpod/flutter_riverpod.dart' show FutureProvider, Provider;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../application/business_kind_commands.dart';
import '../data/supabase_business_kind_repository.dart';
import '../domain/business_kind.dart';
import '../domain/business_profile.dart';
import '../domain/business_shape.dart';
import '../domain/known_business_kind.dart';
import '../domain/setup_status.dart';
import '../domain/setup_steps_for_kind.dart';
import '../domain/switched_off_by_kind.dart';
import '../domain/workspace_feature.dart';
import 'local_setup_providers.dart';
import 'settings_providers.dart';
import 'workspace_providers.dart';

part 'business_kind_providers.g.dart';

@Riverpod(keepAlive: true)
BusinessKindRepository businessKindRepository(Ref ref) =>
    SupabaseBusinessKindRepository(ref.watch(selectedWorkspaceClientProvider));

/// The kinds of business, in their order.
@riverpod
Future<List<BusinessKind>> businessKinds(Ref ref) =>
    ref.watch(businessKindRepositoryProvider).kinds();

/// What the selected workspace says it is (coworking until it says otherwise).
@riverpod
Future<BusinessProfile> businessProfile(Ref ref) async =>
    BusinessProfile.fromSettings(
      await ref.watch(currentSettingsProvider.future),
    );

/// The kinds the selected workspace itself said it is ([saidBusinessKinds]); null while it never said one.
final saidBusinessKindsProvider = FutureProvider.autoDispose<Set<KnownBusinessKind>?>(
  (ref) async => saidBusinessKinds(await ref.watch(currentSettingsProvider.future)),
  name: 'saidBusinessKindsProvider',
);

/// What the kind chooser does.
@riverpod
BusinessKindCommands businessKindCommands(Ref ref) => BusinessKindCommands(
  ref.watch(businessKindRepositoryProvider),
  ref.watch(workspaceRepositoryProvider),
  ref.watch(settingsRepositoryProvider),
);

/// #4407 — what the selected business is (places, services, shop), from its effective features, its primary kind and its
/// kinds (`BusinessShape` names the sources and which wins). Watched, never awaited (the settings are a long chain): until the
/// kinds and the profile are both read, and when one cannot be, no kind keeps places off, so nothing is hidden on a guess.
final businessShapeProvider = Provider<BusinessShape>((ref) {
  final kinds = ref.watch(businessKindsProvider);
  final profile = ref.watch(businessProfileProvider);
  return BusinessShape.of(
    features: ref.watch(enabledFeaturesSyncProvider),
    kindKeepsPlacesOff: switch ((kinds, profile)) {
      (AsyncData(value: final k), AsyncData(value: final p)) => switchedOffByKind(WorkspaceFeature.placeBooking, p, k),
      _ => false,
    },
    kinds: profile.value?.kinds ?? const [],
  );
});

/// #4223, #4232 — the setup status a business is shown: a business whose kind
/// keeps places off has no place step in it, so no list, "Next" or resume line
/// can name one; an association keeps the step for its fee. Every reader of the
/// guide's status reads this one. A server
/// that names no first goal leaves it to the app's own table, once the
/// settings say what kind of business it is.
@riverpod
AsyncValue<SetupStatus> visibleSetupStatus(Ref ref, String workspaceId) {
  final noPlaces = ref.watch(businessShapeProvider).kindKeepsPlacesOff;
  final settings = ref.watch(currentSettingsProvider);
  final features = ref.watch(enabledFeaturesSyncProvider);
  return ref.watch(workspaceSetupStatusProvider(workspaceId)).whenData((s) {
    final kind = KnownBusinessKind.fromCode(saidMainKind(settings.value));
    final shown = noPlaces
        ? s.withoutSteps(setupStepsHiddenWithoutPlaces(kind))
        : s;
    return switch (settings) {
      // a server that offers a choice says itself that no goal counts; only one whose steps are hidden here is replaced
      AsyncData() when shown.firstGoal == null && (s.goalChoices.goals.isEmpty || s.firstGoal != null) =>
        shown.withGoalOfKind(kind?.code, features: features),
      _ => shown,
    };
  });
}

/// #4619 — the business's floors, the places in use a kind sheet keeps by default. Wired by the app from the plan
/// (feature_sheets_wiring.dart): the workspace never imports it. Without the wiring, none.
final placesInUseProvider = FutureProvider<int>((ref) async => 0, name: 'placesInUseProvider');
