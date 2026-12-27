// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Working alone at a desk, in German. One size per file: a second test of the whole
// app in one process would keep the first one in memory.
import 'package:flutter_test/flutter_test.dart';

import 'project_alone_walk.dart';
import 'project_walk_kit.dart';

void main() {
  testWidgets(
    'at a desk and in German, Bruno times his own work, invoices it and reads what is left after a part payment',
    (tester) => walkAlone(tester, size: walkDesk, language: 'de'),
  );
}
