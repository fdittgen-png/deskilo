// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Time of a member on a phone, in English. One size per file: a second test of the whole
// app in one process would keep the first one in memory.
import 'package:flutter_test/flutter_test.dart';

import 'project_member_time_walk.dart';
import 'project_walk_kit.dart';

void main() {
  testWidgets(
    'on a phone, time is sent back with a reason, corrected, accepted and ready to invoice',
    (tester) => walkMemberTime(tester, size: walkPhone, language: 'en'),
  );
}
