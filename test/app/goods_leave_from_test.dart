// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery sheet names the one place the business sells from, as the server reads its setting; two places with the code,
// or none, are never guessed.
import 'package:deskilo/app/goods_leave_from.dart';
import 'package:deskilo/core/settings/settings.dart' show SettingsSet;
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/workspace/domain/setting_place.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/setting_places_provider.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _ws = Workspace(id: 'ws-1', name: 'W', countryCode: 'FR', currencyCode: 'EUR', timezone: 'Europe/Paris', inviteCode: 'x');
const _shop = SettingPlace(id: 'p-1', code: 'MAIN', path: 'Site B › Shop');
const _store = SettingPlace(id: 'p-2', code: 'MAIN', path: 'Site A › Store');

/// The place the goods leave from when the business sells from [setting] and has [places].
Future<String?> _leaveFrom(String setting, List<SettingPlace> places) async {
  final container = ProviderContainer(
    overrides: [
      goodsLeaveFromApp,
      currentWorkspaceProvider.overrideWith((ref) async => _ws),
      settingPlacesProvider.overrideWith((ref, _) async => places),
      currentSettingsProvider.overrideWith((ref) async => SettingsSet(const {}, {settingKeyInvoiceSalePlace: setting})),
    ],
  );
  addTearDown(container.dispose);
  container
    ..listen(goodsLeaveFromProvider, (_, _) {})
    ..listen(settingPlacesProvider('ws-1'), (_, _) {});
  await container.read(currentWorkspaceProvider.future);
  await container.read(settingPlacesProvider('ws-1').future);
  await container.read(currentSettingsProvider.future);
  return container.read(goodsLeaveFromProvider);
}

void main() {
  test('goods leave from the one place the business sells from; which of two is not guessed', () async {
    expect(await _leaveFrom('MAIN', const [_shop]), 'Site B › Shop');
    expect(await _leaveFrom('', const [_shop]), 'Site B › Shop', reason: 'without a word it is MAIN, as the server reads it');
    expect(await _leaveFrom('MAIN', const [_shop, _store]), isNull);
    expect(await _leaveFrom('BACK', const [_shop, _store]), isNull);
  });
}
