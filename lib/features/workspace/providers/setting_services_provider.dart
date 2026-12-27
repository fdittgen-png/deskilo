// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The services of a business a setting may name. The composition root (lib/app) wires the catalogue behind it (the
// workspace feature never imports the money feature); with nothing wired none is offered.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/setting_service.dart';

/// The services on offer in the business with the given id, by name.
final settingServicesProvider = FutureProvider.autoDispose.family<List<SettingService>, String>(
  (ref, workspaceId) async => const <SettingService>[],
  name: 'settingServicesProvider',
);
