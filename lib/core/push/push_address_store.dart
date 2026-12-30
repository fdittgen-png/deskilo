// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

part 'push_address_store.g.dart';

/// Where the push address of this device stands.
enum PushAddress {
  /// No server holds it.
  free,

  /// A server may hold it for the person who is signed in.
  held,

  /// A server may hold it for somebody who left: it has to be given up.
  giveUp,
}

/// Remembers on this device, over a restart of the app, where its push address stands.
abstract class PushAddressStore {
  Future<PushAddress> read();
  Future<void> write(PushAddress address);
}

class _PrefsPushAddressStore implements PushAddressStore {
  const _PrefsPushAddressStore();

  static const _key = 'push_address';

  @override
  Future<PushAddress> read() async {
    final kept = (await SharedPreferences.getInstance()).getString(_key);
    return kept == null ? PushAddress.free : PushAddress.values.byName(kept);
  }

  @override
  Future<void> write(PushAddress address) async => (await SharedPreferences.getInstance()).setString(_key, address.name);
}

@Riverpod(keepAlive: true)
PushAddressStore pushAddressStore(Ref ref) => const _PrefsPushAddressStore();
