// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The place the goods of a delivery leave from, as the delivery sheet names it: the money feature reads neither the settings
// nor the places of the workspace itself.
import 'package:flutter_riverpod/misc.dart' show Override;

import '../features/money/providers/goods_delivery_providers.dart' show goodsLeaveFromProvider;
import '../features/workspace/domain/setting_place.dart';
import '../features/workspace/providers/setting_places_provider.dart';
import '../features/workspace/providers/settings_providers.dart' show currentSettingsProvider;
import '../features/workspace/providers/workspace_providers.dart' show currentWorkspaceProvider;

/// Reads the one place the open business sells from, by its path. Null while it is not read, and when the setting names no
/// one place in use: a delivery would be refused then, so none is guessed.
final Override goodsLeaveFromApp = goodsLeaveFromProvider.overrideWith((ref) {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  final settings = ref.watch(currentSettingsProvider).value;
  if (workspaceId == null || settings == null) return null;
  final places = ref.watch(settingPlacesProvider(workspaceId)).value;
  if (places == null) return null;
  return placeOfSetting('${settings.effective[settingKeyInvoiceSalePlace] ?? ''}', places).place?.path;
});
