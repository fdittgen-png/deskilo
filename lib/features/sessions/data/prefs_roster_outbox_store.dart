// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5254 -- the roster's unsent commands in the device's preferences: one text, ids and request ids only (no name, no
// token, no time). Every owner's commands share it; each is sent only by its own owner.
import '../../../core/storage/prefs_stores.dart';
import '../domain/roster_outbox.dart';

class PrefsRosterOutboxStore extends PrefsStringStore implements RosterOutboxStore {
  const PrefsRosterOutboxStore() : super('session_roster_outbox_v1');
}
