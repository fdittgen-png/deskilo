// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk guards on the person's own week and on the week of the classes, on
// the Demo at 1024, 1440 and 1920.
import 'package:flutter_test/flutter_test.dart';

import 'desk_calendar_guard_cases.dart';
import 'experience_guards.dart';

void main() {
  setUpAll(() => loadSheetFonts(always: true));

  calendarGuardCases(calendarGuardPages.sublist(4));
}
