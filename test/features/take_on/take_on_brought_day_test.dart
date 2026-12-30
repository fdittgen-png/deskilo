// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A file stands in the list with the day and time it was brought in the time zone of its business, not in that of the device.
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/presentation/take_on_files_list.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  tearDown(WorkspaceTime.reset);

  testWidgets('a file brought at midnight of the business has its new day', (tester) async {
    final file = TakeOnBatch(
      id: 'f', kind: TakeOnKind.customers, fileName: 'customers.csv', state: TakeOnState.applied, counts: const TakeOnCounts(rows: 1),
      broughtAt: DateTime.utc(2030, 12, 31, 12),
    );
    // noon in London is the first of January at two in the morning on Kiritimati, whatever the device says
    WorkspaceTime.install('Pacific/Kiritimati');
    await pumpApp(
      tester,
      const Scaffold(body: SingleChildScrollView(child: TakeOnFilesList(workspaceId: 'w'))),
      overrides: [...standardTestOverrides(), takeOnBatchesProvider('w').overrideWith((ref) async => [file])],
    );
    await tester.pump();
    expect(find.textContaining('2031'), findsOneWidget);
    expect(find.textContaining('2030'), findsNothing);
  });
}
