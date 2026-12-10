// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #780, #1651, #4746 -- the chosen endpoint kept on THIS device, and the pending switch beside it.
import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import 'backend_endpoint.dart';

/// Persists the chosen endpoint on THIS device. Null = the compiled
/// defaults, which is what an untouched install (and every store build)
/// uses.
abstract class BackendSettingsStore {
  Future<BackendEndpoint?> read();
  Future<void> write(BackendEndpoint? endpoint);

  /// #1651 — the pending switch, if a save has not been followed by a
  /// restart yet.
  Future<BackendSwitchRecord?> readSwitch();
  Future<void> writeSwitch(BackendSwitchRecord? record);
}

class PrefsBackendSettingsStore implements BackendSettingsStore {
  const PrefsBackendSettingsStore();

  static const _urlKey = 'backend_supabase_url';
  static const _keyKey = 'backend_supabase_key';
  static const _switchKey = 'backend_switch_pending';
  static const _previousUrlKey = 'backend_previous_url';
  static const _previousKeyKey = 'backend_previous_key';

  @override
  Future<BackendEndpoint?> read() async {
    final prefs = await SharedPreferences.getInstance();
    return _endpoint(prefs.getString(_urlKey), prefs.getString(_keyKey));
  }

  static BackendEndpoint? _endpoint(String? url, String? key) {
    if (url == null || key == null || url.isEmpty || key.isEmpty) return null;
    return BackendEndpoint(url, key);
  }

  @override
  Future<void> write(BackendEndpoint? endpoint) async {
    final prefs = await SharedPreferences.getInstance();
    if (endpoint == null) {
      await prefs.remove(_urlKey);
      await prefs.remove(_keyKey);
      return;
    }
    await prefs.setString(_urlKey, endpoint.url.trim());
    await prefs.setString(_keyKey, endpoint.key.trim());
  }

  @override
  Future<BackendSwitchRecord?> readSwitch() async {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_switchKey) != true) return null;
    return BackendSwitchRecord(
      previous: _endpoint(
        prefs.getString(_previousUrlKey),
        prefs.getString(_previousKeyKey),
      ),
    );
  }

  @override
  Future<void> writeSwitch(BackendSwitchRecord? record) async {
    final prefs = await SharedPreferences.getInstance();
    if (record == null) {
      await prefs.remove(_switchKey);
      await prefs.remove(_previousUrlKey);
      await prefs.remove(_previousKeyKey);
      return;
    }
    await prefs.setBool(_switchKey, true);
    final previous = record.previous;
    if (previous == null) {
      await prefs.remove(_previousUrlKey);
      await prefs.remove(_previousKeyKey);
    } else {
      await prefs.setString(_previousUrlKey, previous.url);
      await prefs.setString(_previousKeyKey, previous.key);
    }
  }
}
