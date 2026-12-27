// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4921 — the person's switch for keys without Ctrl/⌘ (G then T, J, `?`): on by default, stored on this device only,
// because a keyboard is a device's. Off, a key that a screen reader or a speech tool types by itself never acts
// (WCAG 2.1.4); the Ctrl/⌘ keys still answer. Every ShortcutHost reads it.
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Where the switch is kept.
@visibleForTesting
abstract interface class BareKeysStore {
  Future<bool> read();
  Future<void> write({required bool on});
}

class _PrefsBareKeysStore implements BareKeysStore {
  const _PrefsBareKeysStore();

  static const _key = 'shortcuts_bare_keys_on';

  @override
  Future<bool> read() async =>
      (await SharedPreferences.getInstance()).getBool(_key) ?? true;

  @override
  Future<void> write({required bool on}) async =>
      (await SharedPreferences.getInstance()).setBool(_key, on);
}

@visibleForTesting
final bareKeysStoreProvider = Provider<BareKeysStore>(
  (ref) => const _PrefsBareKeysStore(),
);

/// Whether keys without Ctrl/⌘ answer on this device.
class BareKeysSwitch extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.watch(bareKeysStoreProvider).read();

  Future<void> set({required bool on}) async {
    await ref.read(bareKeysStoreProvider).write(on: on);
    state = AsyncData(on);
  }
}

final bareKeysSwitchProvider = AsyncNotifierProvider<BareKeysSwitch, bool>(
  BareKeysSwitch.new,
  name: 'bareKeysSwitchProvider',
);

/// The switch as a host reads it: on until this device's choice is read, and when it cannot be.
bool bareKeysOn(WidgetRef ref) =>
    ref.watch(bareKeysSwitchProvider).value ?? true;
