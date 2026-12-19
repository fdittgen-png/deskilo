// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5254 -- the roster's queue of unsent commands in memory: a test's device.
import 'package:deskilo/features/sessions/domain/roster_outbox.dart';

/// [value] survives a new reader of the same text, as a restart would.
class InMemoryRosterOutboxStore implements RosterOutboxStore {
  InMemoryRosterOutboxStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String? text) async => value = text;
}
