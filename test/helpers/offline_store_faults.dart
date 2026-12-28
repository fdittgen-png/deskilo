// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4940 -- the till's offline store with the faults a device's storage has: a write that fails before anything lands, a write
// that lands and then fails, and a store that cannot be read back afterwards. One harness for the offline queue's durability
// (#4940), its single writer (#4960) and its recovery (#4962).
import 'package:deskilo/features/money/domain/till_offline_queue.dart';

/// How the next writes fail.
enum OfflineWriteFault {
  /// Nothing lands; the write throws.
  beforeCommit,

  /// The new state lands; the write throws all the same (its answer was lost).
  afterCommit,
}

class FaultyOfflineStore implements OfflineStore {
  FaultyOfflineStore([this.text]);

  /// What the store holds.
  String? text;

  /// The fault of each next write, taken in order; empty: writes succeed.
  final List<OfflineWriteFault> writeFaults = [];

  /// Reads that fail, from now on, until set back.
  bool readFails = false;

  /// While set, a compare-and-write waits for it: the device is slow, and other things happen before the write lands.
  Future<void>? slow;

  int writes = 0;
  int wipes = 0;

  @override
  Future<String?> read() async {
    if (readFails) throw StateError('storage unavailable');
    return text;
  }

  @override
  Future<void> write(String json) async {
    writes++;
    final fault = writeFaults.isEmpty ? null : writeFaults.removeAt(0);
    if (fault == OfflineWriteFault.afterCommit) text = json;
    if (fault != null) throw StateError('write failed');
    text = json;
  }

  // compares and writes in one step, as one device's store does; the write's faults are those of [write]
  @override
  Future<bool> writeIf(String? expected, String json) async {
    if (slow case final wait?) await wait;
    if (readFails) throw StateError('storage unavailable');
    if (text != expected) return false;
    await write(json);
    return true;
  }

  /// What was kept aside, with its note, in order.
  final List<(String raw, String note)> aside = [];

  /// A copy kept aside fails: the device has no room.
  bool asideFails = false;

  @override
  Future<void> keepAside(String raw, String note) async {
    if (asideFails) throw StateError('no room');
    aside.add((raw, note));
  }

  @override
  Future<void> wipe() async {
    text = null;
    wipes++;
  }
}
