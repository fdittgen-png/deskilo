// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The notice "a site needs a business of its own" opens the invoices already issued from such a site: their number in
// the button, a full page on a phone and a panel at the desk, a row that opens its invoice, further pages, the empty
// list and a failed read. A server without the list leaves the notice as it was.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/money/domain/foreign_site_invoices.dart';
import 'package:deskilo/features/money/presentation/widgets/foreign_site_invoices_page.dart';
import 'package:deskilo/features/workspace/domain/workspace_readiness.dart';
import 'package:deskilo/features/workspace/presentation/widgets/workspace_readiness_card.dart';
import 'package:deskilo/features/workspace/providers/local_setup_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// Answers the pages it is given, by the invoice they follow; [failing] makes the next read fail.
class _Invoices implements ForeignSiteInvoicesRepository {
  _Invoices(this.pages);

  final Map<String?, ForeignSiteInvoicePage?> pages;
  bool failing = false;

  @override
  Future<ForeignSiteInvoicePage?> fetchPage(String workspaceId, {String? before}) async {
    if (failing) throw StateError('no connection');
    return pages[before];
  }
}

/// An invoice of the Zürich site.
ForeignSiteInvoice _invoice(String id, {bool voided = false}) => ForeignSiteInvoice(
  id: id,
  number: 'F-$id',
  day: '2025-02-01',
  site: 'Zürich',
  country: 'CH',
  amountCents: 12000,
  currency: 'EUR',
  voided: voided,
);

/// Shows [home] in a window of [width] over [invoices]; answers the addresses opened from it.
Future<List<String>> _pump(WidgetTester tester, _Invoices invoices, Widget home, {double width = 400}) async {
  tester.view
    ..physicalSize = Size(width, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final opened = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => Scaffold(body: SingleChildScrollView(child: home))),
      GoRoute(
        path: '/invoices/:id',
        builder: (_, state) {
          opened.add(state.uri.path);
          return const Scaffold();
        },
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(localSetup: FakeLocalSetupRepository(), foreignSiteInvoices: invoices),
        workspaceReadinessProvider('ws').overrideWith(
          (ref) async => ReadinessSection.listFromJson([
            {
              'section': 'legal_identity',
              'state': 'needs_configuration',
              'required': true,
              'route': '/settings/sites',
              'reason': 'site_needs_house',
            },
          ]),
        ),
      ],
      child: MaterialApp.router(
        routerConfig: router,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return opened;
}

const _open = ValueKey('foreign-site-invoices-open');

/// The card with its sections shown.
Future<List<String>> _pumpCard(WidgetTester tester, _Invoices invoices, {double width = 400}) async {
  final opened = await _pump(tester, invoices, const WorkspaceReadinessCard(workspaceId: 'ws'), width: width);
  await tester.tap(find.byKey(const ValueKey('workspace-readiness-all')));
  await tester.pumpAndSettle();
  expect(find.byKey(const ValueKey('workspace-readiness-legalIdentity')), findsOneWidget);
  return opened;
}

void main() {
  for (final (width, where) in [(400.0, 'a full page on a phone'), (1300.0, 'a panel at the desk')]) {
    testWidgets('the notice opens the list, $where, and a row opens its invoice', (tester) async {
      final opened = await _pumpCard(
        tester,
        _Invoices({
          null: ForeignSiteInvoicePage(total: 2, rows: [_invoice('b', voided: true), _invoice('a')]),
        }),
        width: width,
      );
      expect(find.text('Show the invoices (2)'), findsOneWidget);
      await tester.ensureVisible(find.byKey(_open));
      await tester.tap(find.byKey(_open));
      await tester.pumpAndSettle();
      final page = tester.getSize(find.byType(ForeignSiteInvoicesPage));
      expect(page.width, width == 400 ? 400 : lessThan(width));
      expect(find.textContaining('your accountant decides'), findsOneWidget);
      expect(find.textContaining('Zürich · Switzerland · Voided'), findsOneWidget);
      expect(find.textContaining('120.00'), findsNWidgets(2));
      await tester.tap(find.text('F-a'));
      await tester.pumpAndSettle();
      expect(opened, ['/invoices/a']);
    });
  }

  testWidgets('further invoices are read on request; a failed read keeps what was read', (tester) async {
    final invoices = _Invoices({
      null: ForeignSiteInvoicePage(total: 2, rows: [_invoice('b')], next: 'b'),
      'b': ForeignSiteInvoicePage(total: 2, rows: [_invoice('a')]),
    });
    await _pump(tester, invoices, const SizedBox(height: 800, child: ForeignSiteInvoicesPage(workspaceId: 'ws')));
    const more = ValueKey('foreign-site-invoices-more');
    invoices.failing = true;
    await tester.tap(find.byKey(more));
    await tester.pumpAndSettle();
    expect(find.text('F-b'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    invoices.failing = false;
    await tester.tap(find.byKey(more));
    await tester.pumpAndSettle();
    expect([find.text('F-b'), find.text('F-a')], everyElement(findsOneWidget));
    expect(find.byKey(more), findsNothing);
  });

  testWidgets('no such invoice: the notice has no button and the list says so', (tester) async {
    final none = _Invoices({null: const ForeignSiteInvoicePage()});
    await _pumpCard(tester, none);
    expect(find.byKey(_open), findsNothing);
    await _pump(tester, none, const SizedBox(height: 800, child: ForeignSiteInvoicesPage(workspaceId: 'ws')));
    expect(find.text('No invoice was issued from such a site.'), findsOneWidget);
  });

  testWidgets('a server without the list leaves the notice without the button', (tester) async {
    await _pumpCard(tester, _Invoices({null: null}));
    expect(find.byKey(_open), findsNothing);
  });

  testWidgets('a failed read is said, never an empty list, and Try again reads it', (tester) async {
    final invoices = _Invoices({
      null: ForeignSiteInvoicePage(total: 1, rows: [_invoice('a')]),
    })..failing = true;
    await _pump(tester, invoices, const SizedBox(height: 800, child: ForeignSiteInvoicesPage(workspaceId: 'ws')));
    expect(find.text('No invoice was issued from such a site.'), findsNothing);
    invoices.failing = false;
    await tester.tap(find.byKey(const ValueKey('foreign-site-invoices-retry')));
    await tester.pumpAndSettle();
    expect(find.text('F-a'), findsOneWidget);
  });
}
