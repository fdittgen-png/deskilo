// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever works with the invoices reaches the inbox without the platform's settings, and whoever keeps the settings
// does so without the inbox: what the page shows for each set of rights, and what "What needs you" counts. On a phone
// and on a wide screen.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/features/money/domain/einvoice_gateway.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/inbound_einvoice.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/attention_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/test_workspace_context.dart';

const _finances = WorkspacePermission.viewFinances;
const _expenses = WorkspacePermission.approveExpenses;
const _integrations = WorkspacePermission.manageIntegrations;

/// The sets of rights of the brief: what the page shows for each, and whether the invoices are theirs to decide.
const _people = [
  (name: 'finances and expenses', rights: {_finances, _expenses}, settings: false, inbox: true, works: true),
  (name: 'finances alone', rights: {_finances}, settings: false, inbox: true, works: false),
  (name: 'integrations alone', rights: {_integrations}, settings: true, inbox: false, works: false),
  (name: 'all three', rights: {_finances, _expenses, _integrations}, settings: true, inbox: true, works: true),
];

/// A supplier's invoice with the number [number].
String _ubl(String number) =>
    '<?xml version="1.0" encoding="UTF-8"?><Invoice><ID>$number</ID><IssueDate>2026-12-01</IssueDate>'
    '<DocumentCurrencyCode>EUR</DocumentCurrencyCode>'
    '<AccountingSupplierParty><Party><PartyLegalEntity><RegistrationName>Papeterie Dupré</RegistrationName>'
    '</PartyLegalEntity></Party></AccountingSupplierParty>'
    '<TaxTotal><TaxAmount>20.00</TaxAmount></TaxTotal><LegalMonetaryTotal>'
    '<TaxExclusiveAmount>100.00</TaxExclusiveAmount><TaxInclusiveAmount>120.00</TaxInclusiveAmount>'
    '</LegalMonetaryTotal></Invoice>';

/// A platform whose state is counted when it is read, and never answers a person who may not read it.
class _Platform extends DemoEInvoiceTransmissions {
  _Platform(super._m);

  /// Whether the person may read the state.
  bool answers = false;
  int reads = 0;

  @override
  Future<EInvoiceProviderStatus> fetchEInvoiceStatus(String workspaceId) {
    reads++;
    return answers ? super.fetchEInvoiceStatus(workspaceId) : Completer<EInvoiceProviderStatus>().future;
  }
}

/// The money of a business whose platform is [platform].
class _Money extends DemoMoney {
  _Money({required this.answers});

  final bool answers;
  late final _Platform platform = _Platform(this)..answers = answers;

  @override
  DemoEInvoiceTransmissions get eInvoices => platform;
}

/// An inbox with one invoice taken by hand, one waiting and one set aside.
Future<FakeEInvoiceInboxRepository> _inbox() async {
  final inbox = FakeEInvoiceInboxRepository();
  await inbox.ingest('ws', _ubl('H-1'), parseInboundEInvoice(_ubl('H-1')));
  final at = DateTime.utc(2026, 12, 20, 9);
  inbox.deliveries.addAll([
    DemoDelivery.xml(_ubl('W-1'), id: 'waits', arrivedAt: at, fileName: 'w.xml'),
    DemoDelivery.xml(_ubl('S-1'), id: 'aside', arrivedAt: at, fileName: 's.xml')..state = DeliveryState.setAside,
  ]);
  return inbox;
}

/// The part of the page under [key].
Finder _by(String key) => find.byKey(ValueKey(key));

/// Opens the page at its address, as somebody with [rights].
Future<_Money> _open(
  WidgetTester tester,
  FakeEInvoiceInboxRepository inbox,
  Set<WorkspacePermission> rights, {
  required double width,
  bool delivery = true,
}) async {
  await tester.binding.setSurfaceSize(Size(width, 3200));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  final money = _Money(answers: rights.contains(_integrations));
  final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'einvoiceCustomerDelivery': delivery});
  workspace.workspaces[0] = workspace.workspaces[0].copyWith(countryCode: 'FR');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace),
        myPermissionsProvider.overrideWithValue(rights),
        eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/einvoice-config'));
  await tester.pumpAndSettle();
  return money;
}

void main() {
  for (final width in const [390.0, 1440.0]) {
    for (final who in _people) {
      testWidgets('at ${width.toInt()} px the page of ${who.name}', (tester) async {
        final inbox = await _inbox();
        final money = await _open(tester, inbox, who.rights, width: width);

        // the settings, with their form and its Save, or the received invoices under a title of their own
        for (final key in ['einvoice-provider-section', 'einvoice-save']) {
          expect(_by(key), who.settings ? findsOneWidget : findsNothing, reason: key);
        }
        expect(find.text('E-invoicing platform'), who.settings ? findsWidgets : findsNothing);
        expect(find.text('Received e-invoices'), who.settings ? findsNothing : findsOneWidget);
        if (!who.settings) expect(money.platform.reads, 0, reason: 'the platform is not theirs to read');

        expect(_by('einvoice-inbox'), who.inbox ? findsOneWidget : findsNothing);
        expect(_by('receiving-duty-line'), who.settings ? findsOneWidget : findsNothing);

        // what waits is filed on opening by whoever may, and stays where it is for everybody else
        final numbers = {for (final d in inbox.documents) d.number};
        expect(numbers, who.works ? {'H-1', 'W-1'} : {'H-1'});
        expect(find.textContaining('Papeterie Dupré · H-1'), who.inbox ? findsOneWidget : findsNothing);
        final byHand = inbox.documents.firstWhere((d) => d.number == 'H-1').id;
        for (final key in ['inbox-add', 'inbox-match-$byHand', 'inbox-reject-$byHand', 'arrived-all-the-same-aside']) {
          expect(_by(key), who.works ? findsOneWidget : findsNothing, reason: key);
        }
        expect(_by('inbox-draft-$byHand'), findsNothing, reason: 'a purchase is captured by whoever manages purchases');
        expect(_by('arrived-save-aside'), who.inbox ? findsOneWidget : findsNothing, reason: 'reading includes the file');
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('leaving the received invoices asks nothing', (tester) async {
    await _open(tester, await _inbox(), const {_finances, _expenses}, width: 390);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Received e-invoices'), findsNothing);
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('whoever sees the finances finds no empty page while receiving e-invoices is off', (tester) async {
    await _open(tester, await _inbox(), const {_finances, _expenses}, width: 390, delivery: false);
    expect(find.text('Received e-invoices'), findsNothing);
    expect(find.text('E-invoicing platform'), findsNothing);
  });

  for (final who in _people) {
    test('"What needs you" for ${who.name}: ${who.works ? 'all three, and its line opens' : 'nothing'}', () async {
      final inbox = await _inbox();
      final container = ProviderContainer(
        overrides: [
          ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
          enabledFeaturesSyncProvider.overrideWithValue(const {
            WorkspaceFeature.invoicing,
            WorkspaceFeature.einvoiceCustomerDelivery,
          }),
          myPermissionsProvider.overrideWithValue(who.rights),
          testReadyWorkspaceContext(),
          eInvoiceInboxRepositoryProvider.overrideWithValue(inbox),
        ],
      );
      addTearDown(container.dispose);
      container.listen(attentionProvider, (_, _) {});
      final lines = [
        for (final l in await container.read(attentionProvider.future))
          if (l.source == 'eInvoiceInbox') l,
      ];
      expect(lines.map((l) => l.count), who.works ? [3] : isEmpty);
      for (final l in lines) {
        expect(mayOpen(l.route!, who.rights), isTrue);
      }
    });
  }
}
