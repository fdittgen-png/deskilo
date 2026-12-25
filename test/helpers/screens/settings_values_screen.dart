// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the settings values over the real registry, in the whole app at its address.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/instance/settings_bundle_asset.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../go_route.dart';
import '../mock_providers.dart';
import '../replacing_overrides.dart';

/// Every setting of the registry the app ships.
List<SettingDefinition> shippedSettings() => [
  for (final row in jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List)
    SettingDefinition.fromJson(row),
];

/// Opens [path] of the app in a window of [size], as the owner of a business that may change single values; the store
/// keeps what is saved. As [operator] the person also runs the installation.
Future<FakeSettingsRepository> pumpSettingsValues(
  WidgetTester tester, {
  String path = '/settings/values',
  Size size = const Size(390, 900),
  bool operator = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final registry = shippedSettings();
  final store = FakeSettingsRepository(registry);
  final business = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {WorkspaceFeature.configurableSettings.dbKey: true},
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: replacingOverrides(standardTestOverrides(workspace: business), [
        settingsRepositoryProvider.overrideWithValue(store),
        settingsBundleLoaderProvider.overrideWithValue(() async => registry),
        isPlatformOwnerProvider.overrideWith((ref) async => operator),
      ]),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await goToRoute(tester, path);
  await tester.pumpAndSettle();
  return store;
}
