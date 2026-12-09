// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../cache/cache_scope.dart';
import 'backend_config.dart';
import 'backend_endpoint.dart';
import 'backend_probe.dart';
import 'backend_settings_store.dart';
import 'reference_backend.dart';

export 'backend_endpoint.dart';
export 'backend_probe.dart';
export 'backend_settings_store.dart';
export 'backend_settings_text.dart';
export 'reference_backend.dart';

part 'backend_settings.g.dart';

/// #780 -- the device's server: its store, the URL the process was booted on, the endpoint in force with its switch
/// and undo, and the probe's transport. #4746: the endpoint's rules, the store, the probe and the words are units of
/// their own, exported from here.
@Riverpod(keepAlive: true)
BackendSettingsStore backendSettingsStore(Ref ref) =>
    const PrefsBackendSettingsStore();

/// #1651 — the URL this PROCESS was initialised with, which is what every
/// RPC still targets whatever the store now holds. Empty when the process
/// was not booted through `initializeApp` (tests, Demo).
@Riverpod(keepAlive: true)
String bootedBackendUrl(Ref ref) => bootBackendUrl;

/// The endpoint in force: the stored one, or the compiled default.
/// Startup reads the store directly (before any provider exists); this
/// provider is what Settings displays and edits.
@Riverpod(keepAlive: true)
class ActiveBackend extends _$ActiveBackend {
  @override
  Future<BackendEndpoint> build() async =>
      await ref.watch(backendSettingsStoreProvider).read() ??
      compiledDefaultEndpoint ??
      // #2343 — a build without a default is only ever running here
      // once a server was chosen; the reference is the honest fallback
      // for a store emptied behind the process's back.
      referenceEndpoint;

  /// True while this device uses the app's own default instance — in a
  /// build that ships none (#2343), the reference deployment it offers.
  static bool isDefault(BackendEndpoint endpoint) => BackendConfig.hasDefault
      ? endpoint.url == BackendConfig.supabaseUrl
      : isReferenceBackend(endpoint.url);

  /// Stores a custom endpoint; null resets to the default. Takes effect
  /// on the next start — `Supabase.initialize` runs once per process, so
  /// the caller signs out and asks for a restart rather than pretending
  /// the switch was live. The endpoint it replaces is kept (#1651) so the
  /// switch can be undone until that restart.
  Future<void> setEndpoint(BackendEndpoint? endpoint) async {
    final store = ref.read(backendSettingsStoreProvider);
    final previous = await store.read();
    final pending = await store.readSwitch();
    // A second save before the restart still undoes to what the PROCESS
    // runs on, not to the intermediate choice.
    await store.writeSwitch(
      pending ?? BackendSwitchRecord(previous: previous),
    );
    // #2343 — "the app's server" in a build that ships none is the
    // reference deployment, stored by name: an empty store there means
    // "ask at the next start", which nobody asked for here.
    await store.write(
      endpoint ?? (BackendConfig.hasDefault ? null : referenceEndpoint),
    );
    ref.invalidateSelf();
  }

  /// #1651 — puts the endpoint back to what this process runs on. True
  /// when there was a pending switch to undo.
  Future<bool> undoSwitch() async {
    final store = ref.read(backendSettingsStoreProvider);
    final pending = await store.readSwitch();
    if (pending == null) return false;
    await store.write(pending.previous);
    await store.writeSwitch(null);
    ref.invalidateSelf();
    return true;
  }
}

/// #1651 — the pending switch, read alongside the active endpoint.
@riverpod
Future<BackendSwitchRecord?> pendingBackendSwitch(Ref ref) async {
  ref.watch(activeBackendProvider);
  return ref.watch(backendSettingsStoreProvider).readSwitch();
}

@Riverpod(keepAlive: true)
BackendProbeTransportFactory backendProbeTransport(Ref ref) =>
    SupabaseProbeTransport.new;
