// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4720 -- the app's price units mirror the server's: the case rows of pgTAP 720 are run on the mirror, and its units are
// the ones the latest price_unit_known knows.
import 'dart:io';

import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

const _pgtap = 'supabase/tests/database/720_price_rule_lines.sql';

List<List<String>> _rows(String marker) {
  final text = File(_pgtap).readAsStringSync();
  final begin = text.indexOf('-- $marker:begin');
  final end = text.indexOf('-- $marker:end');
  expect(begin, greaterThan(-1), reason: '$marker:begin in $_pgtap');
  expect(end, greaterThan(begin), reason: '$marker:end in $_pgtap');
  final row = RegExp(r"^\s*\((.*)\),\s*$");
  return [
    for (final line in text.substring(begin, end).split('\n').skip(1))
      if (row.firstMatch(line) case final m?) [for (final f in m.group(1)!.split(',')) f.trim().replaceAll("'", '')],
  ];
}

void main() {
  late tz.Location paris;
  setUpAll(() {
    tzdata.initializeTimeZones();
    paris = tz.getLocation('Europe/Paris');
  });

  DateTime at(String local) {
    final p = local.split(RegExp('[- :]')).map(int.parse).toList();
    return tz.TZDateTime(paris, p[0], p[1], p[2], p[3], p[4]).toUtc();
  }

  PriceUnitRules rules(String gran) => PriceUnitRules(granularity: gran, halfBoundaryMinutes: 780, halfDayHours: 4);

  test('every span holds the units of its pgTAP 720 case row', () {
    final cases = _rows('units-cases');
    expect(cases.length, greaterThan(20));
    for (final c in cases) {
      expect(priceUnitsIn(c[0], at(c[2]), at(c[3]), paris, rules(c[1])), int.parse(c[4]), reason: c.join(' '));
    }
  });

  test('every length ends where its pgTAP 720 case row says', () {
    final cases = _rows('span-cases');
    expect(cases.length, greaterThan(10));
    for (final c in cases) {
      expect(priceUnitSpanEnd(c[0], at(c[2]), int.parse(c[3]), paris, rules(c[1])), at(c[4]), reason: c.join(' '));
    }
  });

  test('a length of n units holds n units, for every unit; a length past ten years has no count', () {
    for (final u in PriceUnit.values.where((u) => u.hasLength)) {
      for (final gran in ['half_day', 'hours']) {
        for (final start in ['2026-01-31 09:00', '2026-03-02 14:00', '2026-03-28 23:30']) {
          for (final n in [1, 2, 3, 4, 5, 17, 120]) {
            final end = priceUnitSpanEnd(u.wire, at(start), n, paris, rules(gran))!;
            final counted = end.difference(at(start)).inHours <= 3660 * 24;
            expect(priceUnitsIn(u.wire, at(start), end, paris, rules(gran)), counted ? n : isNull,
                reason: '${u.wire} $gran $start +$n');
          }
        }
      }
    }
  });

  test('a unit nobody knows has no count, a flat price no length, and lengths and spans are bounded', () {
    expect(priceUnitsIn('fortnight', at('2026-03-02 09:00'), at('2026-03-03 09:00'), paris, rules('half_day')), isNull);
    expect(priceUnitSpanEnd('flat', at('2026-03-02 09:00'), 1, paris, rules('half_day')), isNull);
    expect(priceUnitSpanEnd('day', at('2026-03-02 09:00'), 1001, paris, rules('half_day')), isNull);
    expect(priceUnitSpanEnd('half_day', at('2026-03-02 09:00'), 121, paris, rules('half_day')), isNull);
    expect(priceUnitSpanEnd('half_day', at('2026-03-02 09:00'), 120, paris, rules('half_day')), isNotNull);
    expect(priceUnitsIn('day', at('2026-03-02 09:00'), at('2036-03-10 09:00'), paris, rules('half_day')), isNull);
  });

  test('the units are the ones the latest price_unit_known knows', () {
    final defs = Directory('supabase/migrations').listSync().whereType<File>().map((f) => f.path).toList()..sort();
    final known = RegExp(r"function public\.price_unit_known\(p_unit text\)[\s\S]*?select p_unit in \(([^)]*)\)");
    String? list;
    for (final path in defs) {
      final m = known.firstMatch(File(path).readAsStringSync());
      if (m != null) list = m.group(1);
    }
    expect(list, isNotNull);
    final units = RegExp(r"'([a-z_]+)'").allMatches(list!).map((m) => m.group(1)).toSet();
    expect(PriceUnit.values.map((u) => u.wire).toSet(), units);
  });
}
