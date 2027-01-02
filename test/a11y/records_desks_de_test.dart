// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desks of records in German, a language of long words, in every size of the walk.
import 'package:flutter_test/flutter_test.dart';

import '../ux/experience_guards.dart' show loadRealFonts;
import 'records_desks_walk.dart';

void main() {
  // Named here and not in the walk: real fonts stay for every later test of the process, and the bundles read from the
  // text of a test file that it has to run alone.
  setUpAll(loadRealFonts);
  walkRecordsDesks('de');
}
