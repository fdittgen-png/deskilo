// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The printed analytics report in a design of the business's own that is
// refused: the report still comes out, and the person is told that another
// design was used.
import 'package:deskilo/features/money/domain/invoice_pdf_template.dart';
import 'package:deskilo/features/money/presentation/design_fallbacks.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_export.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/bi_report_fixture.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  for (final (layout, refused) in const [
    ('<report-layout><body><nosuch/></body></report-layout>', true),
    ('<report-layout><body><text>x</text></body></report-layout>', false),
  ]) {
    testWidgets('an own analytics layout is ${refused ? 'refused: the report comes out and it is said' : 'printed'}',
        (tester) async {
      late (BuildContext, WidgetRef) page;
      await pumpApp(
        tester,
        Consumer(builder: (context, ref, _) {
          page = (context, ref);
          return const SizedBox();
        }),
        overrides: [
          ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
          enabledFeaturesSyncProvider.overrideWithValue(
              {WorkspaceFeature.invoicePdfTemplate, WorkspaceFeature.reportLayouts}),
          invoicePdfTemplateProvider.overrideWith((ref) async => InvoicePdfTemplate(layouts: {'bi_analytics': layout})),
        ],
      );
      await tester.pumpAndSettle();
      await page.$2.read(invoicePdfTemplateProvider.future);
      designFallbacks.take();
      final bytes = await tester.runAsync(() => BiSnapshotPrinter(page.$1, page.$2).pdf(fixtureSnapshot()));
      expect(bytes, isNotEmpty);
      expect(designFallbacks.take(), refused);
    });
  }
}
