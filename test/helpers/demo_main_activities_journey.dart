// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4620 -- the Demo's main activities: in the head (it rents places and gives
// classes) Ada puts the classes first for the members through the setting the
// app ships; a member (Bruno) then opens the app on the classes, then Reserve and the
// calendar, and the staff keep the calendar first, then Reserve.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/shell/main_activities.dart';
import 'package:deskilo/app/shell/main_activity_device.dart';
import 'package:deskilo/app/shell/main_activity_lead.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_flags.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

const _memberRights = {
  WorkspacePermission.makeReservations,
  WorkspacePermission.viewCalendar,
};

const _clerkRights = {
  ..._memberRights,
  WorkspacePermission.manageReservations,
  WorkspacePermission.issueInvoices,
};

/// Whether the Demo head shows each role its main activities in the order the
/// business chose.
Future<bool> mainActivitiesJourney() async {
  final registry = jsonDecode(
    File('assets/instance/settings_registry.json').readAsStringSync(),
  ) as List<Object?>;
  final store = FakeSettingsRepository([
    for (final row in registry) SettingDefinition.fromJson(row),
  ]);
  await store.setValue(
    workspaceId: demoFirstSpaceId,
    key: 'menu.member_first_activity',
    value: 'classes',
  );
  final settings = await store.load(demoFirstSpaceId);
  final lead = MainActivityLead.fromCodes(
    staff: settings.read<String>('menu.staff_first_activity'),
    member: settings.read<String>('menu.member_first_activity'),
  );
  final features = effectiveFeatures(
    resolveEnabledFeatures({
      for (final e in demoFeatureFlags.entries) e.key: e.value == true,
    }),
  );
  final member = mainActivitiesFor(features, _memberRights, lead: lead);
  final clerk = mainActivitiesFor(features, _clerkRights, lead: lead);
  // On his own phone Bruno puts the calendar first: his device wins over the business's choice.
  final device = InMemoryMainActivityFirstStore();
  final container = ProviderContainer(
    overrides: [mainActivityFirstStoreProvider.overrideWithValue(device)],
  );
  await container.read(deviceFirstActivityProvider.future);
  await container
      .read(deviceFirstActivityProvider.notifier)
      .set(MainActivity.calendar);
  final own = mainActivitiesFor(
    features,
    _memberRights,
    lead: container.read(mainActivityLeadProvider),
  );
  container.dispose();
  return features.contains(WorkspaceFeature.mainActivitiesOrder) &&
      _starts(member, [
        MainActivity.classes,
        MainActivity.reserve,
        MainActivity.calendar,
      ]) &&
      _starts(clerk, [MainActivity.calendar, MainActivity.reserve]) &&
      device.activity == 'calendar' &&
      _starts(own, [
        MainActivity.calendar,
        MainActivity.reserve,
        MainActivity.classes,
      ]);
}

bool _starts(List<MainActivity> order, List<MainActivity> head) =>
    order.length >= head.length &&
    [for (var i = 0; i < head.length; i++) order[i] == head[i]].every((x) => x);
