// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A standalone invoice of four lines, for the tests that measure where its lines stand.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../helpers/mock_providers.dart';
import 'document_page.dart';
import 'four_line_quote.dart' show settleLines;

/// Opens an invoice made out to Atelier Lumi, with four lines of two days at 450.00, on a page of [size], read in [locale]
/// at the text [scale]. With [shell] it stands beside the menu of the business.
Future<void> openFourLineInvoice(WidgetTester tester, Size size, {String locale = 'en', double scale = 1, bool shell = false}) async {
  final customers = FakeBillingCustomerRepository();
  await pumpDocumentPage(
    tester,
    path: '/invoicing/standalone/new',
    size: size,
    locale: locale,
    scale: scale,
    shell: shell,
    screen: StandaloneInvoiceScreen(
      projectDraft: {
        'draft_id': 'd-1',
        'revision': 1,
        'customer': 'c-1',
        'day': '2026-11-21',
        'due': '2026-12-21',
        'reference': '',
        'order': '',
        'lines': [
          for (var i = 1; i <= 4; i++)
            {
              'line_id': 'l-$i',
              'description': 'Consulting $i',
              'quantity': '2',
              'unit': {'code': 'day', 'label': 'day'},
              'unit_price': '450.00',
            },
        ],
      },
    ),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      billingCustomersReadableProvider.overrideWithValue(true),
      enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.standaloneInvoicing}),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances}),
    ],
  );
  await settleLines(tester);
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  final workspaceId = container.read(currentWorkspaceProvider).value!.id;
  customers.seed(
    workspaceId,
    const BillingParty(
      subjectId: 'c-1',
      revision: 1,
      capacity: 'business',
      draft: BillingPartyDraft(company: 'Atelier Lumi', city: 'Pezenas', countryCode: 'FR'),
    ),
  );
  container.invalidate(billingCustomersProvider(workspaceId));
  await settleLines(tester);
}
