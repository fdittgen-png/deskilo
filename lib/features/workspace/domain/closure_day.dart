// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

part 'closure_day.freezed.dart';

/// One whole-day closure of a workspace (#127). [day] is date-only
/// (local midnight, no time component) in the workspace's calendar;
/// the server rejects reservations and check-ins touching it.
@freezed
sealed class ClosureDay with _$ClosureDay implements SystemStamped {
  const factory ClosureDay({
    required String id,
    required String workspaceId,
    required DateTime day,
    required String reason,

    /// #5119 — the open-data source this day was imported from; null = the
    /// workspace's own day.
    String? source,

    /// The year and the region (ISO 3166-2; null = nationwide) the import
    /// was for.
    int? sourceYear,
    String? sourceRegion,

    /// The last import that found this day in the source.
    DateTime? refreshedAt,

    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _ClosureDay;
}
