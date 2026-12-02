// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4420 -- the date pickers' windows keep their length when their call sites read them by name.
import 'package:deskilo/core/time/picker_windows.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each picker window keeps its length', () {
    expect(PickerWindows.pastYear, const Duration(days: 366));
    expect(PickerWindows.nextTwoYears, const Duration(days: 730));
    expect(PickerWindows.tenYears, const Duration(days: 3650));
    expect(PickerWindows.fiveYears, const Duration(days: 1830));
  });
}
