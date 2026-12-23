// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dates of a repeated rental: by the business's clock, counted from the first, and bounded as the server bounds them.
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

void main() {
  tzdata.initializeTimeZones();
  final paris = tz.getLocation('Europe/Paris');

  /// The repeat of an office from [start] to [end], wall times in Paris, until [until].
  RentalWindows windows(DateTime start, DateTime end, RentalRepeat repeat, DateTime until) => rentalSeriesWindows(
    (
      workspaceId: 'ws-1',
      place: (kind: RentalPlaceKind.office, id: 'o-1'),
      startsAt: tz.TZDateTime(paris, start.year, start.month, start.day, start.hour).toUtc(),
      endsAt: tz.TZDateTime(paris, end.year, end.month, end.day, end.hour).toUtc(),
      unit: null,
      units: null,
      repeat: repeat,
      until: until,
    ),
    paris,
    const PriceUnitRules(),
  );

  test('ten o\'clock stays ten o\'clock over the clock change', () {
    final w = windows(DateTime(2027, 3, 23, 10), DateTime(2027, 3, 23, 12), RentalRepeat.weekly, DateTime(2027, 3, 30)).windows;
    expect([for (final d in w) d.startsAt], [DateTime.utc(2027, 3, 23, 9), DateTime.utc(2027, 3, 30, 8)]);
  });

  test('the 31st of a month without one is its last day', () {
    final w = windows(DateTime(2027, 8, 31, 10), DateTime(2027, 8, 31, 11), RentalRepeat.monthly, DateTime(2027, 11, 30)).windows;
    expect([for (final d in w) d.day], [for (final (m, d) in [(8, 31), (9, 30), (10, 31), (11, 30)]) DateTime(2027, m, d)]);
  });

  test('sixty dates are the most, and a last day before the first is none', () {
    final first = DateTime(2028, 1, 4, 10);
    final end = DateTime(2028, 1, 4, 11);
    expect(windows(first, end, RentalRepeat.weekly, DateTime(2029, 2, 20)).windows, hasLength(60));
    expect(windows(first, end, RentalRepeat.weekly, DateTime(2029, 2, 27)).problem, RentalSeriesProblem.tooMany);
    expect(windows(first, end, RentalRepeat.weekly, DateTime(2028, 1, 3)).problem, RentalSeriesProblem.untilBeforeStart);
  });

  test('a rental longer than a week does not repeat every week', () {
    final w = windows(DateTime(2027, 1, 4, 10), DateTime(2027, 1, 12, 10), RentalRepeat.weekly, DateTime(2027, 2));
    expect((w.problem, w.day), (RentalSeriesProblem.overlap, DateTime(2027, 1, 11)));
  });

  group('the Demo', () {
    const office = (kind: RentalPlaceKind.office, id: 'o-1');

    /// Every Monday from 10 to 11 in January 2027: the 4th, 11th, 18th and 25th.
    RentalSeriesAsk mondays({PriceUnit? unit}) => (
      workspaceId: 'ws-1',
      place: office,
      startsAt: DateTime.utc(2027, 1, 4, 9),
      endsAt: unit == null ? DateTime.utc(2027, 1, 4, 10) : null,
      unit: unit,
      units: unit == null ? null : 1,
      repeat: RentalRepeat.weekly,
      until: DateTime(2027, 1, 31),
    );

    Future<FakeRentalSeriesRepository> seeded({void Function(RentalPlace, DateTime, DateTime)? refuse}) async {
      final repo = FakeRentalSeriesRepository(location: paris, refuse: refuse);
      await repo.setLines('ws-1', office, [const PriceRuleLine(place: office, unit: PriceUnit.hour, priceMinor: 1000)]);
      return repo;
    }

    Matcher refused(String code, String said) => throwsA(
      isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => '${e.details}', 'details', contains(said)),
    );

    test('leaves out the taken date, and the same request books nothing more', () async {
      final repo = await seeded();
      await repo.rent('ws-1', (
        requestId: 'other', customerId: 'c-2', place: office,
        startsAt: DateTime.utc(2027, 1, 11, 9), endsAt: DateTime.utc(2027, 1, 11, 10), unit: null, units: null,
      ));
      final dates = await repo.seriesDates(mondays());
      expect((dates.free, dates.amountMinor), (3, 3000));
      expect(dates.taken, [DateTime(2027, 1, 11)]);
      final first = await repo.rentSeries(mondays(), requestId: 'r-1', customerId: 'c-1');
      expect((first.booked, first.amountCents), (3, 3000));
      expect(first.taken, [DateTime(2027, 1, 11)]);
      expect(await repo.rentSeries(mondays(), requestId: 'r-1', customerId: 'c-1'), same(first));
      expect(repo.rentals, hasLength(4));
      await expectLater(repo.rentSeries(mondays(), requestId: 'r-1', customerId: 'c-3'), refused(DkCode.dkg30, ''));
      await expectLater(
        repo.rentSeries(mondays(), requestId: 'r-2', customerId: 'c-1'),
        refused(PgCode.exclusionViolation, 'series_all_taken'),
      );
    });

    test('books nothing when one date is refused, and names it', () async {
      final repo = await seeded(
        refuse: (_, from, _) => from.day == 18
            ? throw const PostgrestException(message: 'no lease then', code: DkCode.dkk48, details: '{"reason": "after_end"}')
            : null,
      );
      await expectLater(
        repo.rentSeries(mondays(), requestId: 'r-1', customerId: 'c-1'),
        refused(DkCode.dkk48, '"series_date":"2027-01-18"'),
      );
      expect(repo.rentals, isEmpty);
      await expectLater(
        (await seeded()).rentSeries(mondays(unit: PriceUnit.month), requestId: 'r-1', customerId: 'c-1'),
        refused(DkCode.dkk41, 'series_dates_overlap'),
      );
    });
  });

  test('the app and the server bound a series alike', () {
    final sql = File('supabase/schema/functions/space_rental_series_max_dates.sql').readAsStringSync();
    expect(RegExp(r'select (\d+)').firstMatch(sql)!.group(1), '$maxRentalSeriesDates');
  });

  test('the day a refusal is about is read from its details', () {
    expect(rentalSeriesRefusedDay('{"date": "2027-05-31", "series_date": "2027-06-01"}'), DateTime(2027, 6));
    expect(rentalSeriesRefusedDay('space_rental_no_fee'), isNull);
  });
}
