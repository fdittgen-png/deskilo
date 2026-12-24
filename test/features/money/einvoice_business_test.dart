// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An e-invoice belongs to the business that issued it. While another one is
// shown, its tax reference, its platform and its account answer: nothing may
// be exported or sent then, whenever the change came.
import 'package:deskilo/core/share/file_sharer.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/presentation/invoice_actions.dart' show exportEInvoice, sendEInvoice;
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

/// What came out of the action: the names of the files, and what was posted.
typedef _Out = ({List<String> files, DemoMoney money});

/// A page of the business [shown], with a button that exports an invoice ws-1 has issued.
Future<_Out> _page(WidgetTester tester, {required String shown}) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final money = DemoMoney()..einvoiceGateway = const EInvoiceGatewayConfig(configured: true);
  await money.invoiceCommands.createInvoice(workspaceId: 'ws-1', memberId: 'member-1', period: '2026-06');
  final spaces = FakeWorkspaceRepository.withWorkspace();
  spaces.workspaces[0] = spaces.workspaces[0].copyWith(legalId: 'HRB 12345 B', city: 'Berlin', postalCode: '10115');
  spaces.workspaces.add(spaces.workspaces.first.copyWith(id: 'ws-2', name: 'Another house'));
  final files = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          workspace: spaces,
          fileSharer: ({required bytes, required fileName, required mimeType, text}) async {
            files.add(fileName);
            return FileShareOutcome.sent;
          },
        ),
        testReadyWorkspaceContext(),
      ],
      child: MaterialApp(
        builder: sessionListened,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final business = ref.watch(currentWorkspaceProvider).value;
              // who may send is read on the page, before the tap
              ref
                ..watch(myMemberProvider)
                ..watch(myPermissionsProvider);
              return Column(
                children: [
                  FilledButton(
                    key: const ValueKey('go'),
                    onPressed: () => exportEInvoice(context, ref, money.invoices.single, countryCode: 'DE'),
                    child: Text(business?.id ?? ''),
                  ),
                  FilledButton(
                    key: _network,
                    onPressed: () => sendEInvoice(
                      context,
                      ref,
                      money.invoices.single,
                      seller: const InvoiceParty(name: 'House', country: 'FR', vatId: 'FR32123456789'),
                      buyer: const InvoiceParty(name: 'Customer', country: 'FR'),
                      iban: '',
                      provider: EInvoiceProvider.frPa.wire,
                    ),
                    child: const Text('send'),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await _show(tester, shown);
  return (files: files, money: money);
}

/// The person changes to the business [id].
Future<void> _show(WidgetTester tester, String id) async {
  final container = ProviderScope.containerOf(tester.element(find.byType(Scaffold).first));
  await container.read(activeWorkspaceIdProvider.notifier).select(id);
  await tester.pumpAndSettle();
  expect(find.text(id), findsOneWidget);
}

/// The two ways out of the sheet that need no picture and no font.
const _ways = [ValueKey('invoice-einvoice-share'), ValueKey('invoice-einvoice-send')];

/// Posts the invoice to a network that takes XML, where no stored original is asked for.
const _network = ValueKey('send-xml');

void main() {
  testWidgets('an XML goes to the network only while its business is shown', (tester) async {
    final out = await _page(tester, shown: 'ws-2');
    await _leaveBy(tester, _network);
    expect(out.money.sentEInvoices, isEmpty);
    expect(find.byType(SnackBar), findsNothing);

    await _show(tester, 'ws-1');
    await _leaveBy(tester, _network);
    expect(out.money.sentEInvoices, hasLength(1));
  });

  for (final way in _ways) {
    testWidgets('begun while another business is shown, nothing leaves by ${way.value}', (tester) async {
      final out = await _page(tester, shown: 'ws-2');

      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pumpAndSettle();
      // a sheet that opens all the same is answered, to see what comes of it
      if (find.byKey(way).evaluate().isNotEmpty) await _leaveBy(tester, way);

      expect(out.files, isEmpty);
      expect(out.money.sentEInvoices, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('changed while the sheet is open, nothing leaves by ${way.value}', (tester) async {
      final out = await _page(tester, shown: 'ws-1');

      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pumpAndSettle();
      await _show(tester, 'ws-2');
      await _leaveBy(tester, way);

      expect(out.files, isEmpty);
      expect(out.money.sentEInvoices, isEmpty);
      expect(find.byType(SnackBar), findsNothing);
    });
  }

  testWidgets('in the business that issued it the file is shared, and the invoice sent', (tester) async {
    final out = await _page(tester, shown: 'ws-1');
    for (final way in _ways) {
      await tester.tap(find.byKey(const ValueKey('go')));
      await tester.pumpAndSettle();
      await _leaveBy(tester, way);
    }

    expect(out.files, hasLength(1));
    expect(out.money.sentEInvoices, hasLength(1));
  });
}

/// Taps [way] and gives what it starts the real time a PDF needs.
Future<void> _leaveBy(WidgetTester tester, ValueKey<String> way) async {
  await tester.runAsync(() async {
    await tester.ensureVisible(find.byKey(way));
    await tester.tap(find.byKey(way));
    for (var i = 0; i < 20; i++) {
      await tester.pump();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  });
  await tester.pumpAndSettle();
}
