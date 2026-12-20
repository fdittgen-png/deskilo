// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5119 — a scoped import: the server's verdict parsed, what may be ticked
// and what starts ticked, the coverage that is unknown rather than empty,
// and the in-memory server's rules over two regions and a re-import twice.
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/workspace/application/import_public_holidays.dart';
import 'package:deskilo/features/workspace/domain/closure_day.dart';
import 'package:deskilo/features/workspace/domain/holiday_import.dart';
import 'package:deskilo/features/workspace/domain/public_holidays.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

ImportedHoliday _day(DateTime d, String name, [List<String> regions = const []]) =>
    (day: d, localName: name, name: name, regions: regions);

class _Source implements HolidaySource {
  List<ImportedHoliday> days = [];

  @override
  Future<List<ImportedHoliday>> fetch(String country, int year) async => days;
}

void main() {
  group('holidayReimportFromJson', () {
    test('reads every field and ignores what it does not know', () {
      final r = holidayReimportFromJson({
        'days': [
          {
            'day': '2026-01-06',
            'key': 'Erscheinung des Herrn',
            'locked': false,
            'present': true,
            'origin': 'changed',
            'previous': 'Heilige Drei Könige',
          },
          {'day': '2026-05-01', 'key': 'Tag der Arbeit', 'origin': 'new'},
          {'day': '2026-08-15', 'key': 'X', 'origin': 'from-the-future'},
        ],
        'locked_months': ['2026-06'],
        'created': 0,
        'updated': 1,
        'removed': [
          {'day': '2026-01-01', 'key': 'Neujahr'},
        ],
        'duplicates': [
          {'day': '2026-01-01', 'key': 'Neujahrstag'},
        ],
        'last_refreshed_at': '2026-10-02T08:00:00+00:00',
        'unknown': true,
      });
      expect(r.days.map((d) => d.origin), [
        HolidayOrigin.changed,
        HolidayOrigin.fresh,
        HolidayOrigin.unknown,
      ], reason: 'an origin the app does not know is never offered');
      expect(r.days.first.previous, 'Heilige Drei Könige');
      expect(r.lockedMonths, ['2026-06']);
      expect(r.updated, 1);
      expect(r.removed.single.key, 'Neujahr');
      expect(r.duplicates.single.key, 'Neujahrstag');
      expect(r.isReimport, isTrue);
    });

    test('a malformed answer is refused, never an empty verdict', () {
      expect(
        () => holidayReimportFromJson({'days': ['garbage']}),
        throwsA(isA<JsonShapeException>()),
      );
      expect(() => holidayReimportFromJson(null), throwsA(isA<JsonShapeException>()));
    });

    test('an answer of an older server is a first import with nothing named',
        () {
      final r = holidayReimportFromJson({
        'days': [
          {'day': '2026-01-01', 'key': 'Neujahr', 'present': false},
        ],
        'locked_months': <String>[],
        'created': 0,
      });
      expect(r.isReimport, isFalse);
      expect(r.removed, isEmpty);
      expect(r.days.single.origin, HolidayOrigin.unknown);
      expect(holidayOfferable(r.days.single), isFalse);
    });
  });

  group('ticks', () {
    HolidayVerdict v(HolidayOrigin o, {bool locked = false}) => (
      day: DateTime(2026),
      key: 'k',
      locked: locked,
      origin: o,
      previous: null,
    );

    test('only a new or renamed day outside an invoiced month is offered', () {
      expect(holidayOfferable(v(HolidayOrigin.fresh)), isTrue);
      expect(holidayOfferable(v(HolidayOrigin.changed)), isTrue);
      expect(holidayOfferable(v(HolidayOrigin.fresh, locked: true)), isFalse);
      for (final o in [
        HolidayOrigin.local,
        HolidayOrigin.same,
        HolidayOrigin.other,
        HolidayOrigin.unknown,
      ]) {
        expect(holidayOfferable(v(o)), isFalse, reason: o.name);
      }
    });

    test('a re-import does not tick a new day: an open holiday stays open',
        () {
      expect(
        holidayTickedByDefault(v(HolidayOrigin.fresh), reimport: false),
        isTrue,
      );
      expect(
        holidayTickedByDefault(v(HolidayOrigin.fresh), reimport: true),
        isFalse,
      );
      expect(
        holidayTickedByDefault(v(HolidayOrigin.changed), reimport: true),
        isTrue,
      );
    });
  });

  group('holidayRegionCoverage', () {
    final regional = [_day(DateTime(2026, 1, 6), 'Epiphany', ['DE-BY'])];

    test('a measured regional country with regions is regional', () {
      expect(
        holidayRegionCoverage('de', regional),
        HolidayRegionCoverage.regional,
      );
    });

    test('a regional country whose list names no region is unknown', () {
      expect(
        holidayRegionCoverage('DE', [_day(DateTime(2026), 'Neujahr')]),
        HolidayRegionCoverage.unknown,
      );
    });

    test('a country never measured is unknown, a national one national', () {
      expect(
        holidayRegionCoverage('ZZ', regional),
        HolidayRegionCoverage.unknown,
      );
      expect(
        holidayRegionCoverage('FR', const []),
        HolidayRegionCoverage.nationalOnly,
      );
    });

    test('the coverage table carries its version', () {
      expect(DateTime.tryParse(holidaySourceCoverageVersion), isNotNull);
    });
  });

  group('two regions, a re-import twice', () {
    late FakeWorkspaceRepository repo;
    late _Source source;
    late PublicHolidayImport command;
    const ws = 'ws-1';

    setUp(() {
      repo = FakeWorkspaceRepository.withWorkspace();
      source = _Source();
      command = PublicHolidayImport(source, repo);
      repo.closureDays.add(ClosureDay(
        id: 'own',
        workspaceId: ws,
        day: DateTime(2026, 12, 24),
        reason: 'Our own Christmas Eve',
      ));
    });

    Future<HolidayReimport> importAll(String? region) async {
      final scope = PublicHolidayImport.scopeOf(2026, region);
      final days = holidaysInScope(await command.fetch('DE', 2026), region);
      return command.apply(ws, scope, days, (_) => true);
    }

    test('only the affected days need review; nothing is deleted', () async {
      source.days = [
        _day(DateTime(2026), 'Neujahr'),
        _day(DateTime(2026, 1, 6), 'Heilige Drei Könige', ['DE-BY']),
        _day(DateTime(2026, 12, 24), 'Heiligabend'),
      ];
      final first = await importAll('DE-BY');
      expect(first.created, 2);
      expect(
        repo.closureDays.firstWhere((c) => c.id == 'own').reason,
        'Our own Christmas Eve',
        reason: 'a day of the workspace\'s own is never overwritten',
      );
      final epiphany =
          repo.closureDays.firstWhere((c) => c.day == DateTime(2026, 1, 6));
      expect(epiphany.sourceRegion, 'DE-BY');
      expect(epiphany.sourceYear, 2026);
      expect(epiphany.source, holidaySourceName);
      expect(epiphany.refreshedAt, isNotNull);

      // The source renames Epiphany and drops New Year.
      source.days = [
        _day(DateTime(2026, 1, 6), 'Erscheinung des Herrn', ['DE-BY']),
        _day(DateTime(2026, 12, 24), 'Heiligabend'),
      ];
      final scope = PublicHolidayImport.scopeOf(2026, 'DE-BY');
      final preview = await command.preview(
        ws,
        scope,
        holidaysInScope(source.days, 'DE-BY'),
      );
      expect(preview.isReimport, isTrue);
      expect(preview.days.map((d) => d.origin), [
        HolidayOrigin.changed,
        HolidayOrigin.local,
      ]);
      expect(preview.removed.single.key, 'Neujahr');

      final second = await importAll('DE-BY');
      expect((second.created, second.updated), (0, 1));
      expect(
        repo.closureDays.where((c) => c.day == DateTime(2026)),
        hasLength(1),
        reason: 'a dropped day is named, never deleted',
      );
      final third = await importAll('DE-BY');
      expect((third.created, third.updated), (0, 0));

      // Another region of the same year: the Bavarian day is left alone.
      final bw = await command.preview(
        ws,
        PublicHolidayImport.scopeOf(2026, 'DE-BW'),
        [_day(DateTime(2026, 1, 6), 'Heilige Drei Könige', ['DE-BW'])],
      );
      expect(bw.days.single.origin, HolidayOrigin.other);
      expect(bw.isReimport, isFalse);
    });

    test('a date listed twice is named, and written once', () async {
      final r = await command.preview(
        ws,
        PublicHolidayImport.scopeOf(2026, null),
        [_day(DateTime(2026), 'Neujahr'), _day(DateTime(2026), 'Neujahrstag')],
      );
      expect(r.days, hasLength(1));
      expect(r.duplicates.single.key, 'Neujahrstag');
    });
  });
}
