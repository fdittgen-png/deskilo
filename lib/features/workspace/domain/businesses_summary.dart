// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4621 -- the summary of every business a person runs: one row per business as `my_businesses_summary_v1` answers it
// (today's bookings and sessions on that business's own day, what is owed to it in its own currency, why figures are
// withheld, or that it could not be read), the totals per currency (only where two businesses or more share one, never
// across currencies), and the rule of where the person opens. Pure: no provider, no context.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'member.dart';
import 'workspace.dart';
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// Why a business's figures are not shown.
enum SummaryWithheld {
  none(''),

  /// The person may not read its figures.
  notPermitted('not_permitted'),

  /// Its overview is switched off.
  notEnabled('not_enabled');

  const SummaryWithheld(this.wire);

  final String wire;

  static SummaryWithheld of(String? wire) => values.where((w) => w != none && w.wire == wire).firstOrNull ?? none;
}

/// One business of the summary.
@immutable
class BusinessSummary {
  const BusinessSummary({
    required this.workspaceId,
    required this.name,
    required this.currency,
    this.bookingsToday,
    this.sessionsToday,
    this.unpaidCount,
    this.overdueCount,
    this.overdueMinor,
    this.withheld = SummaryWithheld.none,
    this.failed = false,
  });

  factory BusinessSummary.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'my_businesses_summary_v1');
    return BusinessSummary(
      workspaceId: r.string('workspace_id'),
      name: r.stringOr('name'),
      currency: r.stringOr('currency'),
      bookingsToday: r.intOrNull('bookings_today'),
      sessionsToday: r.intOrNull('sessions_today'),
      unpaidCount: r.intOrNull('unpaid_count'),
      overdueCount: r.intOrNull('overdue_count'),
      overdueMinor: r.intOrNull('overdue_minor'),
      withheld: SummaryWithheld.of(r.stringOrNull('withheld')),
      failed: r.boolOr('failed', fallback: false),
    );
  }

  final String workspaceId;
  final String name;
  final String currency;

  /// Null when not read (a business that failed); [sessionsToday] also when the sessions are off there.
  final int? bookingsToday;
  final int? sessionsToday;
  final int? unpaidCount;
  final int? overdueCount;

  /// In [currency]'s minor units; null when withheld, failed, or of mixed currencies.
  final int? overdueMinor;
  final SummaryWithheld withheld;

  /// The business could not be read: its card says so, the others are shown.
  final bool failed;

  /// Its money figures are read and shown.
  bool get hasFigures => !failed && withheld == SummaryWithheld.none;
}

/// The rows of `my_businesses_summary_v1`.
List<BusinessSummary> businessSummariesOf(Object? json) => [
  for (final row in json is List ? json : const <Object?>[]) BusinessSummary.fromJson(row),
];

/// What the businesses sharing one currency are owed together. [incomplete] when one of them gave no figure.
@immutable
class SummaryCurrencyTotal {
  const SummaryCurrencyTotal({
    required this.currency,
    required this.businesses,
    required this.overdueMinor,
    required this.overdueCount,
    required this.incomplete,
  });

  final String currency;
  final int businesses;
  final int overdueMinor;
  final int overdueCount;
  final bool incomplete;
}

/// The totals per currency, only for a currency two businesses or more share; an amount is never added to another
/// currency's.
List<SummaryCurrencyTotal> summaryTotalsOf(List<BusinessSummary> rows) {
  final byCurrency = <String, List<BusinessSummary>>{};
  for (final row in rows) {
    (byCurrency[row.currency.toUpperCase()] ??= []).add(row);
  }
  return [
    for (final MapEntry(key: currency, value: group) in byCurrency.entries)
      if (group.length >= 2)
        SummaryCurrencyTotal(
          currency: currency,
          businesses: group.length,
          overdueMinor: group.fold(0, (sum, r) => sum + (r.hasFigures ? r.overdueMinor ?? 0 : 0)),
          overdueCount: group.fold(0, (sum, r) => sum + (r.hasFigures ? r.overdueCount ?? 0 : 0)),
          incomplete: group.any((r) => !r.hasFigures || r.overdueMinor == null),
        ),
  ];
}

/// The rights of running a business, besides owning or administering it (the server's list in 1088).
const _runningRights = {
  WorkspacePermission.manageReservations,
  WorkspacePermission.manageServices,
  WorkspacePermission.viewFinances,
};

/// How many businesses [members] run: an active membership that owns, administers or holds a right of running it.
int businessesRunBy(List<Member> members, List<Workspace> workspaces) => members.where((m) {
  if (m.status != MemberStatus.active) return false;
  if (m.isOwner || m.isAdmin) return true;
  final workspace = workspaces.where((w) => w.id == m.workspaceId).firstOrNull;
  return effectivePermissions(m, workspace).intersection(_runningRights).isNotEmpty;
}).length;

/// Why [member] reads no money figures of [workspace], as the server decides: the overview's rights first, then the
/// overview itself.
SummaryWithheld summaryWithheldFor(Member member, Workspace workspace) {
  final rights = effectivePermissions(member, workspace);
  if (!rights.contains(WorkspacePermission.viewFinances) || !rights.contains(WorkspacePermission.viewAnalytics)) {
    return SummaryWithheld.notPermitted;
  }
  final features = effectiveFeatures(resolveEnabledFeatures(workspace.featureFlags));
  return features.contains(WorkspaceFeature.workspaceOverview) ? SummaryWithheld.none : SummaryWithheld.notEnabled;
}

/// Whether the person opens on the summary: it is on where they were last, they run two businesses or more, and they
/// did not choose to open in the last business.
bool opensOnSummary({required bool featureOn, required int businessesRun, required bool lastBusinessChosen}) =>
    featureOn && businessesRun >= 2 && !lastBusinessChosen;

/// Where the summary is read: the server, or the Demo.
abstract interface class BusinessesSummaryPort {
  /// One row per business the person runs, by name.
  Future<List<BusinessSummary>> read();
}
