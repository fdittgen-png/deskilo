// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How many people may lead one class of a business, as its setting says.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/setting_defaults.g.dart';
import '../../workspace/providers/settings_providers.dart' show settingsSetProvider;

const _maxLeadersKey = 'sessions.max_leaders';

/// The most people who may lead one class of a business (`sessions.max_leaders`); the product's own number while the
/// settings are not read. A server whose settings do not name it knows one practitioner per class: one.
final sessionMaxLeadersProvider = Provider.family<int, String>((ref, workspaceId) {
  final set = ref.watch(settingsSetProvider(workspaceId)).asData?.value;
  if (set == null || set.definitions.isEmpty) return SettingDefaults.sessionsMaxLeaders;
  if (!set.definitions.containsKey(_maxLeadersKey)) return 1;
  return switch (set.effective[_maxLeadersKey]) {
    final num value => value.toInt(),
    final other => int.tryParse('${other ?? ''}') ?? SettingDefaults.sessionsMaxLeaders,
  };
});
