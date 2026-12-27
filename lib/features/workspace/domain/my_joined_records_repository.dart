// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The records that were joined into the person's own membership.
import '../../../core/parties/joined_records.dart';

/// Asks which records of a business are the person's own besides their membership.
///
/// A part of the repository of the business: that interface is the sum of these.
abstract interface class MyJoinedRecordsRepository {
  /// The records joined into the caller's membership of [workspaceId], each with the one it went into. A member who may not
  /// read the customers does not find them among the members, yet reads the documents issued to them.
  Future<JoinedRecords> fetchMyJoinedRecords(String workspaceId);
}
