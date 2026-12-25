// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'prefs_stores.dart';

/// Remembers on this device for which businesses receiving suppliers' invoices was seen on. The server says whether it
/// is on, not whether it ever was: with this a check of the connection does not turn on again what a person turned off.
abstract interface class ReceivingSeenStore {
  /// Whether receiving was seen on for the business [workspaceId].
  Future<bool> seenOn(String workspaceId);

  /// Remembers that receiving is on for the business [workspaceId].
  Future<void> markOn(String workspaceId);
}

/// The store of the installed app, one entry per business.
class _PrefsReceivingSeenStore implements ReceivingSeenStore {
  const _PrefsReceivingSeenStore();

  /// The entry of one business.
  PrefsStringStore _entry(String workspaceId) => PrefsStringStore('einvoice_receiving_seen_on_$workspaceId');

  @override
  Future<bool> seenOn(String workspaceId) async => await _entry(workspaceId).read() != null;

  @override
  Future<void> markOn(String workspaceId) => _entry(workspaceId).write('1');
}

/// The store of the Demo and of the tests: it lives as long as they do.
class InMemoryReceivingSeenStore implements ReceivingSeenStore {
  final Set<String> _seen = {};

  @override
  Future<bool> seenOn(String workspaceId) async => _seen.contains(workspaceId);

  @override
  Future<void> markOn(String workspaceId) async => _seen.add(workspaceId);
}

/// Where this device remembers for which businesses receiving was on.
final receivingSeenStoreProvider = Provider<ReceivingSeenStore>((ref) => const _PrefsReceivingSeenStore());
