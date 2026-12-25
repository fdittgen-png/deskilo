// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days a place is open, in as few words as say them.
import 'package:deskilo/features/directory/presentation/public_facet_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const names = ['Sun', 'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat'];
  String days(List<int> weekdays) => weekdayRuns(weekdays, (day) => names[day % 7]);

  test('three days and more in a row are said by their two ends', () {
    expect(days([1, 2, 3, 4, 5]), 'Mon–Fri');
    expect(days([1, 2, 3, 4, 5, 6, 7]), 'Mon–Sun');
    expect(days([1, 2, 4, 5, 6]), 'Mon, Tue, Thu–Sat');
  });

  test('one or two are said by their names, in the order of the week, each once', () {
    expect(days([6]), 'Sat');
    expect(days([7, 6]), 'Sat, Sun');
    expect(days([5, 1, 3, 1]), 'Mon, Wed, Fri');
    expect(days([]), '');
  });
}
