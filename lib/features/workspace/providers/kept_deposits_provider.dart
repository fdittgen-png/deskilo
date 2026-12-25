// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether the business is asked what happens to a deposit it keeps: the page of the settings values shows the choice only
// then.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/state/settled_value.dart';
import '../domain/workspace_feature.dart';
import '../domain/workspace_permission.dart';
import 'service_deposits_provider.dart';
import 'settings_providers.dart';
import 'workspace_providers.dart';

/// The setting with the deposit's share of the price the business asks for every appointment.
const _percentKey = 'sessions.appointment_deposit_percent';

/// True while the appointments are on and a deposit is asked, by the business or by one of its services, for whoever may
/// change the business's settings.
final asksKeptDepositsProvider = Provider.autoDispose<bool>((ref) {
  final workspace = ref.watch(currentWorkspaceProvider).value;
  if (workspace == null ||
      !ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.sessionAppointments) ||
      !ref.watch(myPermissionsProvider).contains(WorkspacePermission.workspaceSettings)) {
    return false;
  }
  final percent = ref.watch(settingsSetProvider(workspace.id)).value?.read<int>(_percentKey) ?? 0;
  // services that could not be read may ask one: the choice is shown rather than kept from the owner
  final ofService = ref.watch(serviceDepositsProvider);
  return percent > 0 || (ofService.settled ?? !ofService.isLoading);
});
