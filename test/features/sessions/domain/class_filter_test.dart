// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 -- the class filters: an open filter keeps every class, a chosen one keeps its own and leaves out a class with
// no value for it; the choices are each key once, in the order of their words, and a row naming none offers nothing. And
// how a class is named in a calendar file.
import 'package:deskilo/features/sessions/domain/class_calendar_file.dart';
import 'package:deskilo/features/sessions/domain/class_filter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('an open filter keeps all; a chosen one keeps its own and leaves out a class naming none', () {
    expect(ClassFilter.none.keeps(service: 's1'), isTrue);
    expect(ClassFilter.none.active, isFalse);

    final yoga = ClassFilter.none.withService('s1').withLevel('Beginner');
    expect(yoga.active, isTrue);
    expect(yoga.keeps(service: 's1', level: 'Beginner'), isTrue);
    expect(yoga.keeps(service: 's1', level: 'Advanced'), isFalse);
    expect(yoga.keeps(service: 's1'), isFalse, reason: 'a class with no level is not a beginner class');
    expect(yoga.withLevel(null).keeps(service: 's1'), isTrue);
    expect(ClassFilter.none.withPractitioner('p1').keeps(practitioners: ['p2']), isFalse);
  });

  test('the choices are each key once, in the order of their words; a row naming none offers nothing', () {
    final rows = [('s2', 'yoga'), ('s1', 'Barre'), ('s2', 'yoga'), ('', 'nameless'), ('s3', '')];
    final choices = classFilterChoices(rows, (r) => (key: r.$1, label: r.$2));
    expect(choices, [(key: 's1', label: 'Barre'), (key: 's2', label: 'yoga')]);
  });

  test('a class is called the same in every calendar file, and its booking is never named there', () {
    expect(classUid('ws-1', 'b1'), classUid('ws-1', 'b1'), reason: 'a file read again lands on the same entry');
    expect(classUid('ws-1', 'b1'), isNot(anyOf(contains('b1'), classUid('ws-2', 'b1'))));
  });
}
