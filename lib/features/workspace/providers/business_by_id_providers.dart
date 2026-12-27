// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a page about one chosen business reads of it, whichever business is open: its members' names and what is on in it.
// Each read goes to the installation that holds the business, as the rows of the privacy page do.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/backend/context_client_providers.dart' show selectedWorkspaceHostProvider;
import '../../../core/privacy/recording_privacy.dart';
import '../../../core/privacy/recording_providers.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_repository.dart';
import 'member_display_providers.dart';
import 'workspace_core_providers.dart';
import 'workspace_schema_providers.dart';

/// Where the members of the business of an id are read: on its own host while it is the open one, else on the installation
/// the person is signed in to.
final _workspaceRepositoryOfProvider = Provider.autoDispose.family<WorkspaceRepository, String>((ref, id) {
  final host = ref.watch(selectedWorkspaceHostProvider);
  return ref.watch(host == null || host.workspaceId == id ? workspaceRepositoryProvider : workspaceListRepositoryProvider);
}, name: 'workspaceRepositoryOfProvider');

/// What is on in the business of an id; nothing for one the person does not belong to.
final enabledFeaturesOfProvider = FutureProvider.autoDispose.family<Set<WorkspaceFeature>, String>((ref, id) async {
  final open = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id));
  if (open == id) return ref.watch(enabledFeaturesProvider.future);
  // the schema is that of the open business's installation: it says nothing of a business on another one
  final schema = ref.watch(selectedWorkspaceHostProvider) == null ? ref.watch(currentWorkspaceSchemaProvider) : null;
  final mine = await ref.watch(myWorkspacesProvider.future);
  final business = mine.where((w) => w.id == id).firstOrNull;
  if (business == null) return const {};
  return effectiveFeatures(
    resolveEnabledFeatures(business.featureFlags),
    country: business.countryCode,
    schema: schema,
    withoutNeeds: needsLeftOut(business.featureFlags, schema),
  );
}, name: 'enabledFeaturesOfProvider');

/// member id → display name for the business of an id. Invented names while the open business or this one is being filmed.
final memberNamesOfProvider = FutureProvider.autoDispose.family<Map<String, String>, String>((ref, id) async {
  final open = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id));
  if (open == id) return ref.watch(memberNamesProvider.future);
  final recording = ref.watch(recordingPrivacyProvider);
  final repository = ref.watch(_workspaceRepositoryOfProvider(id));
  final features = ref.watch(enabledFeaturesOfProvider(id).future);
  final names = await repository.fetchMemberNames(id);
  if (!recording && !(await features).contains(WorkspaceFeature.recordingPrivacy)) return names;
  return {for (final MapEntry(:key, :value) in names.entries) key: recordingName(key, value)};
}, name: 'memberNamesOfProvider');
