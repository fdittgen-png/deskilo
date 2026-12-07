// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'book_chart.dart';

/// #1869 — where book profiles are read and saved: `book_profiles` and
/// `save_book_profile` (0335) on a server, a map in the demo and tests.
abstract class BookProfileRepository {
  /// Every version of every issuer's profile in [workspaceId].
  Future<List<BookProfile>> fetchBookProfiles(String workspaceId);

  /// Saves [profile] against the revision it was read at (0 for a new
  /// version). Null when someone saved that version since: nothing was
  /// written.
  Future<BookProfile?> saveBookProfile(BookProfile profile);

  /// #1869 B — every issuer's accounts and role mappings in [workspaceId].
  Future<({List<BookAccount> accounts, List<BookMapping> mappings})>
  fetchBookChart(String workspaceId);

  /// Saves [account] against the revision it was read at (0 for a new
  /// one). Null when stale. Throws [BookChartRefused] for a code another
  /// account of the issuer has, or a change an entry kind's use forbids.
  Future<BookAccount?> saveBookAccount(BookAccount account);

  /// #4645 — removes [account], read at its revision; false when stale.
  /// Throws [BookChartRefused] when an entry kind uses it.
  Future<bool> deleteBookAccount(BookAccount account);

  /// Saves the mapping of [role] (for the rate group [qualifier], #2365)
  /// for [issuerSiteId] from [effectiveFrom] against [expectedRevision] (0
  /// for a new version). Null when stale.
  Future<BookMapping?> saveBookMapping({
    required String workspaceId,
    required String issuerSiteId,
    required BookRole role,
    required String accountId,
    required DateTime effectiveFrom,
    required int expectedRevision,
    String? qualifier,
  });

  /// #2365 — the entries the books receive for [issuerSiteId] from [from] to
  /// [to] (`compute_postings`, 0518), with what blocks them.
  Future<PostingSet> fetchPostings(
    String workspaceId,
    String issuerSiteId,
    DateTime from,
    DateTime to,
  );

  /// #2376 — the third party of each of [documentIds] that has one
  /// (`posting_parties`, 0525), by document id.
  Future<Map<String, PostingParty>> fetchPostingParties(
    String workspaceId,
    List<String> documentIds,
  );
}
