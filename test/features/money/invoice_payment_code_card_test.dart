// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An open invoice in Me: on a phone the payment details to copy lead and the
// code is folded, on a wide screen the code stands open; never while recording.
import 'dart:async';

import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

final _invoice = Invoice(
  id: 'i1',
  workspaceId: 'ws-1',
  memberId: 'member-1',
  number: 'INV-2026-0042',
  issuedAt: DateTime(2026, 7, 31),
  title: '2026-07',
  lines: const [InvoiceLine(kind: 'adjustment', label: 'Desk', amountCents: 373680)],
  totalCents: 373680,
  currency: 'EUR',
  memberName: 'Ana Martin',
  memberAddress: '',
  workspaceName: 'Test Space',
  workspaceAddress: '',
  issuerName: '',
  signature: '',
);

final _part = InvoiceMatch(
  invoiceId: 'i1', paidCents: 217760, resolution: 'under_accepted', matchedAt: DateTime(2026, 8, 10));

const _workspace = Workspace(
  id: 'ws-1', name: 'Test Space', countryCode: 'FR', currencyCode: 'EUR',
  timezone: 'Europe/Paris', inviteCode: '', defaultLocale: 'en', environment: 'prod',
  paymentInstructions: {'iban': 'FR76 3000 1007 9412 3456 7890 185'},
  featureFlags: {'invoicing': true},
);

final _card = find.byKey(const ValueKey('invoice-payment-code'));
final _copy = find.byKey(const ValueKey('invoice-payment-code-copy'));
final _picture = find.byKey(const ValueKey('invoice-payment-code-picture'));

/// Opens the invoice's sheet at [width], as its customer unless [payer] is off; [matches] is the read of the payments,
/// which answers with the part payment.
Future<void> _open(
  WidgetTester tester,
  double width, {
  bool payer = true,
  bool recording = false,
  Future<Map<String, InvoiceMatch>> Function()? matches,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), money: DemoMoney()),
        currentWorkspaceProvider.overrideWith((ref) async => _workspace),
        recordingPrivacyProvider.overrideWithValue(recording),
        invoicesProvider.overrideWith((ref) async => [_invoice]),
        invoiceMatchesProvider.overrideWith((ref) => matches?.call() ?? Future.value({'i1': _part})),
      ],
      child: MaterialApp(
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => showInvoiceDetailSheet(
                context,
                ref: ref,
                view: InvoiceDetailView(invoice: _invoice, match: _part, canIssue: false, isEu: true, payer: payer),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const ValueKey('open')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('390: the copy button leads, the code unfolds under it', (tester) async {
    await _open(tester, 390);
    expect(_copy, findsOneWidget);
    expect(_picture, findsNothing);
    final fold = find.byKey(const ValueKey('invoice-payment-code-fold'));
    expect(tester.getTopLeft(_copy).dy, lessThan(tester.getTopLeft(fold).dy));
    await tester.ensureVisible(fold);
    await tester.tap(fold);
    await tester.pumpAndSettle();
    expect(_picture, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('1440: the code stands open with what is left to pay', (tester) async {
    await _open(tester, 1440);
    expect(_picture, findsOneWidget);
    expect(_copy, findsOneWidget);
    expect(find.descendant(of: _card, matching: find.textContaining('1,559.20')), findsOneWidget);
  });

  testWidgets('the copied details name account, amount and invoice', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    await _open(tester, 390);
    await tester.ensureVisible(_copy);
    await tester.tap(_copy);
    await tester.pumpAndSettle();
    expect(copied, allOf(contains('Test Space'), contains('FR7630001007941234567890185'),
        contains('1,559.20'), contains('INV-2026-0042')));
  });

  testWidgets('no code while the payments are being read, nor when the read failed', (tester) async {
    final reading = Completer<Map<String, InvoiceMatch>>();
    await _open(tester, 1440, matches: () => reading.future);
    expect(_card, findsNothing);
    reading.complete({'i1': _part});
    await tester.pumpAndSettle();
    expect(find.descendant(of: _card, matching: find.textContaining('1,559.20')), findsOneWidget);

    await tester.pumpWidget(const SizedBox());
    await _open(tester, 1440, matches: () => Future.error(StateError('no answer')));
    expect(_card, findsNothing);
  });

  testWidgets('the code goes when the payment arrives while the sheet is open', (tester) async {
    var answer = {'i1': _part};
    await _open(tester, 1440, matches: () async => answer);
    expect(_picture, findsOneWidget);
    answer = {
      'i1': InvoiceMatch(
        invoiceId: 'i1', paidCents: 373680, resolution: 'exact', matchedAt: DateTime(2026, 8, 12)),
    };
    ProviderScope.containerOf(tester.element(_card)).invalidate(invoiceMatchesProvider);
    await tester.pumpAndSettle();
    expect(_card, findsNothing);
  });

  testWidgets('nothing for the one who issued it, nothing while recording', (tester) async {
    await _open(tester, 1440, payer: false);
    expect(_card, findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _open(tester, 1440, recording: true);
    expect(_card, findsNothing);
  });
}
