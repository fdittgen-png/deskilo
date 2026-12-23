// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4636 -- a direct engagement invoiced from its page: the standalone invoice opens with the engagement's customer and
// line written in, the person sets the price, checks and issues; the issued line is linked to the engagement, which opens.
// A link the server refuses leaves the issued invoice open and says the engagement still offers the link.
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/core/demo/data/fake_service_fulfilments.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/application/service_fulfilment_commands.dart';
import 'package:deskilo/features/money/domain/service_fulfilment.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/presentation/standalone/document_customer_field.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/service_fulfilment_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
final _now = DateTime.utc(2026, 11, 21, 10);

/// The engagements of the test: any customer is the business's; a link is recorded as asked, or refused.
class _Engagements extends FakeServiceFulfilmentRepository {
  _Engagements(String workspaceId)
    : super(
        workspaceId: workspaceId,
        quotes: FakeCustomerQuoteRepository(clock: () => _now),
        invoices: () => const [],
        matches: () => const {},
        hasCustomer: (_) => true,
        actor: () => 'owner',
        clock: () => _now,
      );

  final links = <({String invoiceId, String lineId})>[];
  FulfilmentRefusal? refuseLink;

  @override
  Future<ServiceFulfilment> linkInvoice(
    String workspaceId,
    String fulfilmentId, {
    required String invoiceId,
    required String lineId,
  }) async {
    if (refuseLink case final refusal?) throw refusal;
    links.add((invoiceId: invoiceId, lineId: lineId));
    return fulfilment(workspaceId, fulfilmentId);
  }
}

/// The Demo keeps timers running: a few frames are all a tap or a typed value needs.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late ProviderContainer container;
  late DemoFixture demo;
  late _Engagements engagements;
  late ServiceFulfilment engagement;

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      final fixture = demo = DemoFixture.build();
      final probe = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
      final workspaceId = (await probe.read(currentWorkspaceProvider.future))!.id;
      probe.dispose();
      engagements = _Engagements(workspaceId);
      container = ProviderContainer(overrides: [
        ...demoOverrides(fixture),
        dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
        // The Demo keeps its own engagements; the screen reads and links through this test's.
        serviceFulfilmentCommandProvider.overrideWithValue(ServiceFulfilmentCommands(engagements)),
        serviceFulfilmentProvider.overrideWith((ref, key) => engagements.fulfilment(key.workspaceId, key.fulfilmentId)),
      ])..listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);
      await container.read(workspaceMembersProvider.future);
      await container.read(memberNamesProvider.future);
      final customer = container
          .read(workspaceMembersProvider)
          .value!
          .firstWhere((m) => m.status == MemberStatus.active && !m.isKiosk);
      engagement = (await engagements.openDirect(
        workspaceId,
        requestId: 'r-1',
        input: DirectEngagementInput(subjectId: customer.id, description: 'Coaching', quantity: '3', unit: lineUnitHour),
      )).fulfilment;
    });
    addTearDown(container.dispose);
    final router = GoRouter(
      initialLocation: '/?engagement=${engagement.id}',
      routes: [
        GoRoute(
          path: '/',
          builder: (_, s) => StandaloneInvoiceScreen(engagementId: s.uri.queryParameters['engagement']),
        ),
        GoRoute(path: '/invoices/:id', builder: (_, s) => Scaffold(body: Text('invoice ${s.pathParameters['id']}'))),
        GoRoute(path: '/money/engagements/:id', builder: (_, s) => Scaffold(body: Text('engagement ${s.pathParameters['id']}'))),
      ],
    );
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('en'),
        ),
      ),
    );
    for (var i = 0; i < 60 && find.byKey(const ValueKey('standalone-customer')).evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  Future<Finder> reveal(WidgetTester tester, String key) async {
    final f = find.byKey(ValueKey(key));
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await _settle(tester);
    return f;
  }

  Future<void> issue(WidgetTester tester) async {
    await tester.enterText(await reveal(tester, 'standalone-line-0-price'), '80');
    await _settle(tester);
    await tester.tap(await reveal(tester, 'standalone-check'));
    await _settle(tester);
    await tester.tap(await reveal(tester, 'standalone-issue'));
    await _settle(tester);
  }

  testWidgets('the invoice opens on the engagement\'s customer and line; issued, its line bills the engagement', (
    tester,
  ) async {
    await open(tester);
    final customer = tester.widget<DocumentCustomerField>(find.byType(DocumentCustomerField));
    expect(customer.value, engagement.subjectId);
    expect(find.text('Coaching'), findsOneWidget, reason: 'the line is the engagement\'s');
    expect(find.text('3'), findsOneWidget);

    await issue(tester);

    expect(find.text('engagement ${engagement.id}'), findsOneWidget, reason: 'the engagement opens with its invoice');
    final link = engagements.links.single;
    final invoice = [
      for (final key in DemoSpaceKey.values) ...demo.space(key).money.invoices,
    ].firstWhere((i) => i.id == link.invoiceId);
    expect(
      invoice.lines.map((l) => (l.commercial as CommercialLineV1?)?.lineId),
      contains(link.lineId),
      reason: 'the line linked is the issued line written from the engagement',
    );
    expect(find.text(_en.engagementSaidLinked), findsOneWidget);
  });

  testWidgets('a link the server refuses leaves the issued invoice open and says where to link it', (tester) async {
    await open(tester);
    engagements.refuseLink = const FulfilmentRefusal(FulfilmentRefusalKind.state, detail: 'taken');

    await issue(tester);

    expect(find.textContaining('invoice inv-'), findsOneWidget, reason: 'the invoice was issued all the same');
    expect(engagements.links, isEmpty);
    expect(find.text(_en.engagementLinkLater), findsOneWidget);
  });
}
