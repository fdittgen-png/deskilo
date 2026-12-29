// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a supplier is told of its invoices, where a person of the buyer meets it: the switch at the link, and the dialog that
// refuses an invoice.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/einvoice_inbox_repository.dart';
import 'package:deskilo/core/help/help_anchors_money.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/einvoice_inbox.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/domain/supplier_told.dart';
import 'package:deskilo/features/money/presentation/widgets/einvoice_inbox_section.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/einvoice_inbox_providers.dart';
import 'package:deskilo/features/money/providers/supplier_told_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The part of the page with [key].
Finder _key(String key) => find.byKey(ValueKey(key));

/// A server that keeps the switch of one link, and refuses an invoice of the inbox [inbox].
class _Server implements SupplierToldRepository {
  _Server({this.told, this.inbox});

  /// The setting as the list of links tells it.
  SupplierTold? told;
  final FakeEInvoiceInboxRepository? inbox;

  /// Set: the setting changes just before the next refusal arrives.
  bool changesFirst = false;

  /// What the switch is refused with.
  PostgrestException? refusal;

  /// Each refusal that was asked, with what the person had been told.
  final List<(String, bool)> refused = [];

  @override
  Future<void> setTold(String workspaceId, String linkId, String requestId, {required bool on}) async {
    if (refusal case final no?) throw no;
    told = (on: on, maySet: true);
  }

  @override
  Future<bool?> readsRefusal(String documentId) async => told?.on;

  @override
  Future<bool> refuse(String documentId, String reason, {required bool supplierReads}) async {
    if (changesFirst) told = (on: !told!.on, maySet: true);
    changesFirst = false;
    refused.add((reason, supplierReads));
    if (supplierReads != told!.on) return false;
    await inbox!.reject(documentId, reason);
    return true;
  }
}

/// Opens the task that manages the link of a party that is a [kind], in [state]; [inbox] holds the functions of the business
/// that give it the inbox of supplier invoices.
Future<void> _openLink(
  WidgetTester tester,
  _Server server, {
  PartyLinkKind kind = PartyLinkKind.supplier,
  BillingPartyLinkState state = BillingPartyLinkState.confirmed,
  Set<WorkspaceFeature> inbox = const {WorkspaceFeature.invoicing, WorkspaceFeature.einvoiceCustomerDelivery},
}) async {
  await pumpApp(
    tester,
    Scaffold(
      body: PartyLinkCard(workspaceId: 'ws', kind: kind, subjectId: 'party', subjectName: 'Boismont'),
    ),
    size: const Size(390, 844),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {WorkspaceFeature.purchases, WorkspaceFeature.interWorkspaceOrders, ...inbox},
      ),
      myPermissionsProvider.overrideWithValue(const {WorkspacePermission.managePurchases}),
      supplierToldRepositoryProvider.overrideWithValue(server),
      partyLinksProvider.overrideWith(
        (ref, key) async => [
          PartyLink(
            id: 'link',
            kind: key.$2,
            subjectId: 'party',
            targetWorkspaceId: 'other',
            state: state,
            requestedAt: DateTime(2026, 12, 20),
            business: 'Boismont',
            told: server.told,
          ),
        ],
      ),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(_key('party-link-open'));
  await tester.pumpAndSettle();
}

/// The switch of the row as it is drawn.
Switch _switch(WidgetTester tester) =>
    tester.widget<Switch>(find.descendant(of: _key('link-refusal-told'), matching: find.byType(Switch)));

/// Shows the inbox with one invoice of a linked supplier, and opens the dialog that refuses it.
Future<void> _openRefusal(WidgetTester tester, _Server server) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        eInvoiceInboxRepositoryProvider.overrideWithValue(server.inbox!),
        supplierToldRepositoryProvider.overrideWithValue(server),
        enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.einvoiceCustomerDelivery}),
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.approveExpenses,
          WorkspacePermission.viewFinances,
        }),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(child: EInvoiceInboxSection(workspaceId: 'ws')),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(_key('inbox-reject-d1'));
  await tester.pumpAndSettle();
}

/// An inbox with one invoice a linked business sent.
FakeEInvoiceInboxRepository _inbox() => FakeEInvoiceInboxRepository()
  ..documents.add(
    const InboxDocument(
      id: 'd1',
      number: 'KC-7',
      issueDate: '2026-12-03',
      currency: 'EUR',
      supplierName: 'Boismont',
      grossCents: 12000,
      status: InboxStatus.received,
      isDelivered: true,
      origins: {InboxOrigin.linked},
    ),
  );

/// Types [reason] and presses the button that refuses.
Future<void> _refuse(WidgetTester tester, String reason) async {
  await tester.enterText(_key('inbox-reject-reason'), reason);
  await tester.tap(_key('inbox-reject-confirm'));
  await tester.pumpAndSettle();
}

void main() {
  group('the switch at the link with a supplier', () {
    testWidgets('goes on and off, and says what the supplier reads and never reads', (tester) async {
      final server = _Server(told: (on: false, maySet: true));
      await _openLink(tester, server);
      expect(_switch(tester).value, isFalse);
      expect(find.text(_en.supplierToldSwitch('Boismont')), findsOneWidget);
      expect(find.text(_en.supplierToldHint('Boismont')), findsOneWidget);
      for (final on in [true, false]) {
        await tester.ensureVisible(_key('link-refusal-told'));
        await tester.tap(find.descendant(of: _key('link-refusal-told'), matching: find.byType(Switch)));
        await tester.pumpAndSettle();
        expect(server.told?.on, on);
        expect(_switch(tester).value, on);
      }
    });

    testWidgets('says at itself why the server refused, and stays off', (tester) async {
      final server = _Server(told: (on: false, maySet: true))
        ..refusal = const PostgrestException(message: 'the link is not confirmed', code: DkCode.dkq22, details: 'no_link');
      await _openLink(tester, server);
      await tester.ensureVisible(_key('link-refusal-told'));
      await tester.tap(find.descendant(of: _key('link-refusal-told'), matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(_switch(tester).value, isFalse);
      final said = [
        for (final t in tester.widgetList<Text>(find.descendant(of: _key('link-refusal-told'), matching: find.byType(Text))))
          t.data ?? '',
      ];
      expect(said, hasLength(3), reason: 'the title, the explanation and the refusal: $said');
      expect(said.last, isNot(_en.counterpartRefused), reason: 'the reason is named');
    });

    testWidgets('is read only for whoever may not set it', (tester) async {
      await _openLink(tester, _Server(told: (on: true, maySet: false)));
      expect(_switch(tester).onChanged, isNull);
      expect(find.textContaining(_en.supplierToldNotYours), findsOneWidget);
    });

    testWidgets('is not offered where the business has no inbox of supplier invoices', (tester) async {
      for (final missing in [WorkspaceFeature.invoicing, WorkspaceFeature.einvoiceCustomerDelivery]) {
        await _openLink(
          tester,
          _Server(told: (on: false, maySet: true)),
          inbox: {WorkspaceFeature.invoicing, WorkspaceFeature.einvoiceCustomerDelivery}..remove(missing),
        );
        expect(_key('party-link-end'), findsOneWidget, reason: 'the link itself is there');
        expect(_key('link-refusal-told'), findsNothing, reason: 'nobody can refuse without ${missing.name}');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });

    testWidgets('stays where it is on without that inbox, until it is switched off', (tester) async {
      final server = _Server(told: (on: true, maySet: true));
      await _openLink(tester, server, inbox: const {});
      expect(_switch(tester).value, isTrue);
      await tester.ensureVisible(_key('link-refusal-told'));
      await tester.tap(find.descendant(of: _key('link-refusal-told'), matching: find.byType(Switch)));
      await tester.pumpAndSettle();
      expect(server.told?.on, isFalse);
      expect(_key('link-refusal-told'), findsNothing);
    });

    testWidgets('has a help symbol that opens its section of the guide', (tester) async {
      await _openLink(tester, _Server(told: (on: false, maySet: true)));
      final dot = tester.widget<HelpDot>(
        find.byWidgetPredicate((w) => w is HelpDot && w.anchor == MoneyHelpAnchor.moneyPurchasesRefusal),
      );
      expect(dot.topic, _en.helpTopicSupplierTold);
    });

    testWidgets('is not there for a teacher, a link that waits, or a server that tells nothing', (tester) async {
      await _openLink(tester, _Server(), kind: PartyLinkKind.teacher);
      expect(_key('link-refusal-told'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await _openLink(tester, _Server(told: (on: false, maySet: true)), state: BillingPartyLinkState.requested);
      expect(_key('link-refusal-told'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await _openLink(tester, _Server());
      expect(_key('link-refusal-told'), findsNothing);
    });
  });

  group('the dialog of a refusal', () {
    testWidgets('says before the button that the supplier reads the reason, where the switch is on', (tester) async {
      final server = _Server(told: (on: true, maySet: true), inbox: _inbox());
      await _openRefusal(tester, server);
      expect(find.text(_en.supplierToldBefore), findsOneWidget);
      await _refuse(tester, 'Wrong price');
      expect(server.refused, [('Wrong price', true)]);
      expect(server.inbox!.documents.single.rejectReason, 'Wrong price');
    });

    testWidgets('says nothing of the kind where it is off', (tester) async {
      final server = _Server(told: (on: false, maySet: true), inbox: _inbox());
      await _openRefusal(tester, server);
      expect(find.text(_en.supplierToldBefore), findsNothing);
      await _refuse(tester, 'Wrong price');
      expect(server.refused, [('Wrong price', false)]);
    });

    testWidgets('asks again with the typed reason when that has changed meanwhile', (tester) async {
      final server = _Server(told: (on: false, maySet: true), inbox: _inbox())..changesFirst = true;
      await _openRefusal(tester, server);
      expect(_key('inbox-reject-changed'), findsNothing);
      await _refuse(tester, 'Wrong price');
      expect(server.inbox!.documents.single.status, InboxStatus.received, reason: 'nothing was refused');
      expect(find.text(_en.supplierToldChanged), findsOneWidget);
      expect(find.text(_en.supplierToldBefore), findsOneWidget);
      expect(find.text('Wrong price'), findsOneWidget);
      await tester.tap(_key('inbox-reject-confirm'));
      await tester.pumpAndSettle();
      expect(server.refused, [('Wrong price', false), ('Wrong price', true)]);
      expect(server.inbox!.documents.single.status, InboxStatus.rejected);
      expect(_key('inbox-reject-reason'), findsNothing);
    });
  });
}
