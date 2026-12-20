// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2051 — importing a year's public holidays from the open-data source.
// #5119 — with its scope (source, year, region), so a re-import previews
// what the source renamed or dropped.
//
// Three steps, one decision each: [fetch] asks the source which days
// exist; [preview] asks the server what it would do with them (locked,
// already present); [apply] sends exactly the days the owner kept. The
// preview and the apply are the same server call with one flag, so the
// days written are the days confirmed. Pure Dart; it does not catch — a
// [HolidaySourceUnavailable] or a server refusal reaches the owner as is.
import '../domain/holiday_import.dart';
import '../domain/public_holidays.dart';
import '../domain/workspace_repository.dart';

class PublicHolidayImport {
  const PublicHolidayImport(this._source, this._workspaces);

  final HolidaySource _source;
  final WorkspaceRepository _workspaces;

  /// Every public holiday of [country] in [year], nationwide and regional.
  Future<List<ImportedHoliday>> fetch(String country, int year) =>
      _source.fetch(country, year);

  /// What WOULD happen to [days], imported for [scope]. Writes nothing.
  /// Every listed day is sent, a date named twice included, so the server
  /// names the duplicates and the days the source dropped (#5119).
  Future<HolidayReimport> preview(
    String workspaceId,
    HolidayImportScope scope,
    List<ImportedHoliday> days,
  ) => _workspaces.importClosureDays(
    workspaceId,
    scope: scope,
    days: _rows(days, (_) => true),
  );

  /// Writes the [kept] days that are new or renamed, and confirms every
  /// listed day of [scope] already imported. Days not kept are sent too,
  /// unticked: the server needs the whole list to know what was dropped.
  Future<HolidayReimport> apply(
    String workspaceId,
    HolidayImportScope scope,
    List<ImportedHoliday> days,
    bool Function(ImportedHoliday day) kept,
  ) => _workspaces.importClosureDays(
    workspaceId,
    scope: scope,
    days: _rows(days, kept),
    apply: true,
  );

  /// The scope of an import of [year] for [region] (null = nationwide).
  static HolidayImportScope scopeOf(int year, String? region) => (
    source: holidaySourceName,
    year: year,
    region: region,
    coverage: holidaySourceCoverageVersion,
  );

  static List<({DateTime day, String name, bool keep})> _rows(
    List<ImportedHoliday> days,
    bool Function(ImportedHoliday day) kept,
  ) => [for (final d in days) (day: d.day, name: d.localName, keep: kept(d))];
}
