// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'push_address_store.g.dart';

/// Remembers on this device, over a restart of the app, that its push address still has to be given up.
abstract class PushAddressStore {
  /// Whether the address still has to be given up.
  Future<bool> read();
  Future<void> write({required bool giveUp});
}

class _PrefsPushAddressStore implements PushAddressStore {
  const _PrefsPushAddressStore();

  static const _key = 'push_address_give_up';

  @override
  Future<bool> read() async => (await SharedPreferences.getInstance()).getBool(_key) ?? false;

  @override
  Future<void> write({required bool giveUp}) async => (await SharedPreferences.getInstance()).setBool(_key, giveUp);
}

@Riverpod(keepAlive: true)
PushAddressStore pushAddressStore(Ref ref) => const _PrefsPushAddressStore();
