// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1274 — what the server says a year's public holidays would do.
//
// The GENERATOR is SQL (`public_holidays(country, year)`), because
// `apply_workspace_template` runs in the database and cannot call Dart.
// A second computus here would be a second source of truth, and the two
// would disagree on an Easter eventually. So this layer parses the
// server's answer and nothing more.
//
// Pure Dart: no Flutter, no l10n — the CLI imports this layer.
library;

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One day the server offered, as it described it.
typedef HolidayDay = ({
  DateTime day,

  /// The key the server returns — `easterMonday`, `armistice`. The app
  /// looks up a localized name by this, so the name never travels.
  String key,

  /// Its month already carries an invoice, so it will NOT be created:
  /// a closure day there would change what that month included, and so
  /// somebody's bill.
  bool locked,

  /// A closure day already exists on this date.
  bool present,
});

/// The server's answer to a preview or an apply.
class HolidayGeneration {
  const HolidayGeneration({
    required this.days,
    required this.lockedMonths,
    required this.created,
  });

  final List<HolidayDay> days;

  /// The months refused, named — `['2026-07']`. Never silent.
  final List<String> lockedMonths;

  /// Rows written. Always 0 for a preview.
  final int created;

  /// What an apply would still create: neither locked nor already there.
  Iterable<HolidayDay> get creatable =>
      days.where((d) => !d.locked && !d.present);

  static const empty =
      HolidayGeneration(days: [], lockedMonths: [], created: 0);
}

/// Parses `generate_closure_days`' jsonb. Unknown fields are ignored so
/// an older client survives a newer server.
HolidayGeneration holidayGenerationFromJson(Map<String, dynamic> json) {
  final rawDays = json['days'];
  return HolidayGeneration(
    days: [
      for (final entry in rawDays is List ? rawDays : const <Object?>[])
        if (entry is Map<String, dynamic> && entry['day'] is String)
          (
            day: DateTime.parse(entry['day'] as String),
            key: '${entry['key'] ?? ''}',
            locked: entry['locked'] == true,
            present: entry['present'] == true,
          ),
    ],
    lockedMonths: [
      for (final m in json['locked_months'] is List
          ? json['locked_months'] as List<Object?>
          : const <Object?>[])
        '$m',
    ],
    created: switch (json['created']) {
      final int n => n,
      final String s => int.tryParse(s) ?? 0,
      _ => 0,
    },
  );
}

// #5119 — an import with its scope, and the server's verdict on it.
//
// An imported closure day keeps its source, the source year, the region
// and the last import that found it. A re-import of the same scope says,
// before anything is written, which days are new, which the source renamed,
// which it no longer lists and which dates it named twice. A day of the
// workspace's own is never overwritten and a dropped day is never deleted:
// the owner decides, the server only applies the days the owner kept
// (`import_closure_days_v2`).

/// The source, year and region one import is for. `region == null` is
/// nationwide days only.
typedef HolidayImportScope = ({
  String source,
  int year,
  String? region,

  /// The version of the coverage table the app read.
  String coverage,
});

/// Where a listed day stands against the workspace's calendar.
enum HolidayOrigin {
  /// Not a closure day yet.
  fresh('new'),

  /// A closure day of the workspace's own: never overwritten.
  local('local'),

  /// Already imported for this scope, under the same name.
  same('same'),

  /// Imported for this scope; the source has renamed it since.
  changed('changed'),

  /// Imported for another source, year or region: left as it is.
  other('other'),

  /// A value this build does not know: never offered, never written.
  unknown('');

  const HolidayOrigin(this.wire);

  final String wire;

  static HolidayOrigin fromWire(Object? wire) => values.firstWhere(
    (o) => o.wire == wire,
    orElse: () => HolidayOrigin.unknown,
  );
}

/// One listed day, as the server judged it.
typedef HolidayVerdict = ({
  DateTime day,

  /// The name the source gives it now.
  String key,

  /// Its month carries an invoice: nothing is written there.
  bool locked,
  HolidayOrigin origin,

  /// The closure day's name today, when there is one.
  String? previous,
});

/// A day by date and name: a dropped day or a repeated date.
typedef HolidayNamedDay = ({DateTime day, String key});

/// The server's answer to a preview or an apply of a scoped import.
class HolidayReimport {
  const HolidayReimport({
    required this.days,
    required this.lockedMonths,
    required this.created,
    required this.updated,
    required this.removed,
    required this.duplicates,
    required this.lastRefreshedAt,
  });

  final List<HolidayVerdict> days;

  /// The months refused, named — `['2026-07']`.
  final List<String> lockedMonths;

  /// Days written; 0 for a preview.
  final int created;

  /// Renamed days written; 0 for a preview.
  final int updated;

  /// Days of this scope the source no longer lists: kept, named.
  final List<HolidayNamedDay> removed;

  /// Later names on a date already listed: never written.
  final List<HolidayNamedDay> duplicates;

  /// The last import of this scope, before this call; null = never.
  final DateTime? lastRefreshedAt;

  /// Whether this scope was imported before.
  bool get isReimport => lastRefreshedAt != null;

  static const empty = HolidayReimport(
    days: [],
    lockedMonths: [],
    created: 0,
    updated: 0,
    removed: [],
    duplicates: [],
    lastRefreshedAt: null,
  );
}

/// Whether the owner may tick [v]: a new day or a renamed one, outside an
/// invoiced month.
bool holidayOfferable(HolidayVerdict v) =>
    !v.locked &&
    (v.origin == HolidayOrigin.fresh || v.origin == HolidayOrigin.changed);

/// Whether [v] starts ticked. A renamed day does. A new day does on a first
/// import; on a re-import it does not, because a day the owner removed to
/// stay open looks new again and must not come back unasked.
bool holidayTickedByDefault(HolidayVerdict v, {required bool reimport}) =>
    holidayOfferable(v) && (v.origin == HolidayOrigin.changed || !reimport);

/// Parses `import_closure_days_v2`' jsonb. Unknown fields are ignored; a
/// malformed answer is a [JsonShapeException], never an empty verdict.
HolidayReimport holidayReimportFromJson(Object? raw) {
  final r = JsonReader.of(raw, context: 'import_closure_days_v2');
  HolidayNamedDay named(JsonReader e) =>
      (day: e.dateTime('day'), key: e.stringOr('key'));
  return HolidayReimport(
    days: r.objects(
      'days',
      (e) => (
        day: e.dateTime('day'),
        key: e.stringOr('key'),
        locked: e.isTrue('locked'),
        origin: HolidayOrigin.fromWire(e.raw('origin')),
        previous: e.stringOrNull('previous'),
      ),
    ),
    lockedMonths: [...r.strings('locked_months')]..sort(),
    created: r.intOrNull('created') ?? 0,
    updated: r.intOrNull('updated') ?? 0,
    removed: r.objects('removed', named),
    duplicates: r.objects('duplicates', named),
    lastRefreshedAt: r.dateTimeOrNull('last_refreshed_at'),
  );
}
