// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier is told of the invoices it sends to this business by a link: that one was refused, with the reason, and
// whether it was opened. Only where this business has switched that on.

/// The setting at a link with a supplier: whether it is [on], and whether the reader may set it ([maySet]).
typedef SupplierTold = ({bool on, bool maySet});

/// How the refusal of an invoice in the inbox ended.
enum InboxRefusal {
  /// It is refused.
  done,

  /// Nothing was refused: a reason is missing.
  needsReason,

  /// Nothing was refused: whether the supplier reads the reason has changed since the person was told.
  changed,
}

/// Sets what a supplier is told, and refuses an invoice in the knowledge of it.
abstract interface class SupplierToldRepository {
  /// Whether the supplier of the inbox entry [documentId] reads the reason of a refusal; null on a server that tells
  /// suppliers nothing. The entry counts as opened.
  Future<bool?> readsRefusal(String documentId);

  /// Refuses the entry [documentId] for [reason]. [supplierReads] is what the person was told before; false when it is no
  /// longer so, and then nothing was refused.
  Future<bool> refuse(String documentId, String reason, {required bool supplierReads});

  /// Switches at the own link [linkId] of [workspaceId] whether its supplier is told.
  Future<void> setTold(String workspaceId, String linkId, String requestId, {required bool on});
}
