// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4373, #4940, #4960, #4962 -- where a till keeps its offline state, and how that state refuses: the store's contract (a
// compare-and-write for one writer at a time, a copy kept aside before anything is dropped) and the refusals the offline queue
// gives when the state cannot be written or read.
import '../../../core/failure/app_failure.dart' show TypedRefusal;
import '../../../core/storage/device_store.dart' show DeviceStore;
import 'till_offline.dart' show OfflineRefusal;

/// Where the device keeps the offline state of a till: the same store the app keeps any state of a device in.
typedef OfflineStore = DeviceStore;

/// The sale could not be recorded: [refusal] says why (a typed basket is never lost: it stays in the till).
class OfflineRecordRefused implements TypedRefusal {
  const OfflineRecordRefused(this.refusal);

  final OfflineRefusal refusal;
}

/// The offline state on the device could not be read (a version this app does not know, or text that is not ours). Nothing is
/// written over it: the sales it may hold are not lost. [TillOfflineQueue.discardUnreadable] drops it, on someone's decision.
class OfflineStoreUnreadable implements TypedRefusal {
  const OfflineStoreUnreadable([this.kind = OfflineUnreadableKind.corrupt]);

  final OfflineUnreadableKind kind;
}

/// #4962 -- why the offline state could not be read, each with its own way on.
enum OfflineUnreadableKind {
  /// Written by a newer app: the app is updated, nothing is dropped.
  newerVersion,

  /// Not readable as the offline state at all.
  corrupt,

  /// Readable, but not consistent: a session twice, a number behind its sales, waiting sales without their offline time, a
  /// request id twice. [TillOfflineQueue.repairInconsistent] keeps every sale it can tell apart.
  inconsistent,

  /// The device's storage did not answer: tried again, nothing is dropped.
  unavailable,
}

/// #4962 -- a decision on unreadable offline state is not one this kind allows (a newer app's state, storage that did not answer).
class OfflineRecoveryRefused implements TypedRefusal {
  const OfflineRecoveryRefused(this.kind);

  final OfflineUnreadableKind kind;
}

/// #4962 -- what a repair kept: the sales that wait to be sent (each once), and those held back because two different sales
/// carried one number (they stay in the copy kept aside, for a manager; never sent on their own).
class OfflineRepair {
  const OfflineRepair({required this.kept, required this.held});

  final int kept;
  final int held;
}

/// #4940 -- the device could not keep the state just made (a sale, a price list, a session): what was kept before stands, and the
/// same act can be tried again. A sale tried again under its attempt id is kept once, whether or not the failed write landed.
class OfflineStoreWriteFailed implements TypedRefusal {
  const OfflineStoreWriteFailed();
}
