// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time of a member at a desk, in German. One size per file: a second test of the whole
// app in one process would keep the first one in memory.
import 'package:flutter_test/flutter_test.dart';

import 'project_member_time_walk.dart';
import 'project_walk_kit.dart';

void main() {
  testWidgets(
    'at a desk and in German, time is sent back with a reason, corrected, accepted and ready to invoice',
    (tester) => walkMemberTime(tester, size: walkDesk, language: 'de'),
  );
}
