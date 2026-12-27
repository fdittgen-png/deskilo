// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of a statement whose bill is approved, for somebody who captured the invoice of the teacher: linking it withdraws
// that bill, so another person has to, whom the page names; for an invoice somebody else captured the page does it.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/sessions/application/session_fee_commands.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

/// The month of the statement: over on the day of the tests.
final _month = DateTime(kTestNow.year, kTestNow.month - 1);

final _engagement = PractitionerEngagement(
  id: 'e-emil',
  practitionerId: 'p-emil',
  kind: EngagementKind.contractor,
  validFrom: DateTime(2025),
  supplierId: 'sup-emil',
  supplierName: 'Emil Brandt Pilates',
);

/// The invoice of the teacher as the purchases list it.
const _invoice = PurchaseSummary(
  id: 'inv',
  kind: PurchaseKind.bill,
  state: PurchaseState.pending,
  category: '',
  reference: 'RE-7',
  currency: 'EUR',
  grossCents: 3000,
  supplierId: 'sup-emil',
);

/// The bills of the statement; with [own] the invoice is the reader's, and the server's answer for that is given.
class _Bills extends InMemoryFeeBills {
  _Bills({required this.own})
    : super(
        bills: const {
          'inv': (
            supplierId: 'sup-emil',
            bill: SessionFeeBill(purchaseId: 'inv', state: 'pending', currency: 'EUR', grossMinor: 3000, reference: 'RE-7'),
          ),
        },
      );

  final bool own;

  @override
  Future<void> requireGivingWay(String purchaseId, {required String invoiceId}) async {
    if (!own) return;
    throw PostgrestException(
      message: 'another person must withdraw the bill for an invoice you captured',
      code: DkCode.dkx11,
      details: jsonEncode({
        'problem': 'self',
        'who': ['Bea'],
        'more': 0,
        'limit': 100,
      }),
    );
  }
}

/// A confirmed statement of 30.00 whose bill is approved.
Future<InMemorySessionFees> _approved(_Bills bills) async {
  final fees = InMemorySessionFees(
    FeeBooks(
      currency: 'EUR',
      today: () => DateTime(kTestNow.year, kTestNow.month, kTestNow.day),
      sessions: () => [
        GivenSession(
          id: 'a',
          practitionerId: 'p-emil',
          engagementId: 'e-emil',
          serviceId: 's-mat',
          startsAt: DateTime(_month.year, _month.month, 3, 18),
          minutes: 60,
        ),
      ],
      engagements: () => [_engagement],
      suppliers: () => const [FeeSupplier(id: 'sup-emil', name: 'Emil Brandt Pilates')],
      practitionerNames: const {'p-emil': 'Emil Brandt'},
      serviceNames: const {'s-mat': 'Mat Pilates'},
      bills: bills,
    ),
    rules: [
      SessionFeeRule(
        id: 'r',
        engagementId: 'e-emil',
        practitionerId: 'p-emil',
        basis: FeeBasis.session,
        amountMinor: 3000,
        currency: 'EUR',
        validFrom: DateTime(2025),
      ),
    ],
  );
  final commands = SessionFeeCommands(fees);
  await commands.propose('ws-1', supplierId: 'sup-emil', month: _month);
  final read = await fees.statements('ws-1', supplierId: 'sup-emil');
  await commands.confirm('ws-1', read.statements.single);
  final bill = (await fees.statements('ws-1', supplierId: 'sup-emil')).statements.single.document!.purchaseId;
  bills.change(bill, state: 'approved');
  return fees;
}

/// Opens the statement at [width] and links the invoice.
Future<void> _link(WidgetTester tester, double width, InMemorySessionFees fees) async {
  tester.view.physicalSize = Size(width, 960);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionResources: InMemorySessionResources(
            offered: (_, _) async => false,
            practitioners: const {
              'ws-1': [SessionPractitioner(id: 'p-emil', displayName: 'Emil Brandt')],
            },
            engagements: InMemoryPractitionerEngagements(
              engagements: {
                'ws-1': [_engagement],
              },
            ),
          ),
        ),
        sessionFeePortProvider.overrideWithValue(fees),
        feeMakesBillProvider.overrideWith((ref, _) async => true),
        purchasesProvider.overrideWith((ref, _) async => const [_invoice]),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            if (f != WorkspaceFeature.recordingPrivacy) f,
        }),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/money/fee-statements/sup-emil'));
  await tester.pumpAndSettle();
  for (final key in ['fee-link', 'fee-invoice-inv']) {
    final it = find.byKey(ValueKey(key));
    await tester.ensureVisible(it);
    await tester.pumpAndSettle();
    await tester.tap(it);
    await tester.pumpAndSettle();
  }
}

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('for one\'s own invoice the page names who links it, and the bill stays ($width)', (tester) async {
      final bills = _Bills(own: true);
      final fees = await _approved(bills);
      await _link(tester, width, fees);
      expect(find.textContaining('Another person has to do this'), findsOneWidget);
      expect(find.textContaining('Bea'), findsOneWidget);
      expect(find.textContaining(DkCode.dkx11), findsNothing);
      expect(bills.gaveWay, isEmpty);
      expect((await fees.statements('ws-1', supplierId: 'sup-emil')).statements.single.generated, isTrue);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an invoice somebody else captured takes the place of the bill', (tester) async {
    final bills = _Bills(own: false);
    final fees = await _approved(bills);
    await _link(tester, 1440, fees);
    expect(bills.gaveWay.values, ['inv']);
    expect((await fees.statements('ws-1', supplierId: 'sup-emil')).statements.single.document!.purchaseId, 'inv');
    expect(find.textContaining('Another person has to do this'), findsNothing);
  });
}
