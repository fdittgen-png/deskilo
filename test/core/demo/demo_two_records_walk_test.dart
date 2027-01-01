// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Margaux Delorme stands twice among the customers of the Demo's first business when the visitor starts with the example of
// joining two records, and once in every other Demo: a visitor joins her two records, sees her pass, her class and her
// invoice with the one that stays, and separates them again. Resetting the Demo brings the two back to be joined once more.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/record_joining/record_joining_providers.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/core/demo/demo_recovery.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/presentation/demo_environment.dart';
import 'package:deskilo/core/demo/seed/demo_two_records_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/take_on/domain/take_on_batch.dart';
import 'package:deskilo/features/take_on/domain/take_on_file.dart';
import 'package:deskilo/features/take_on/domain/take_on_kind.dart';
import 'package:deskilo/features/take_on/providers/take_on_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/demo_journey.dart';

/// The example of the entry page that starts with her two records.
final _example = demoRecoveryCases(AppLocalizationsEn()).singleWhere((c) => c.link.record == DemoRecord.twoRecords);

/// Opens the Demo with [link], the example of the two records without one, and goes to the customers of the first business;
/// answers the container its pages read.
Future<ProviderContainer> _open(WidgetTester tester, {DemoLink? link}) async {
  tester.view.physicalSize = const Size(1440, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(pendingDemoLinkProvider.notifier).hold(link ?? _example.link);
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  await _go(tester, Routes.moneyCustomers);
  return ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
}

/// Goes to [location] and waits for its page.
Future<void> _go(WidgetTester tester, String location) async {
  GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);
  await tester.pumpAndSettle();
}

/// How many passes and classes the desk shows of [id], and how often the page of their invoices lists that of the pass.
Future<({int passes, int classes, int invoices})> _shows(WidgetTester tester, ProviderContainer demo, String id) async {
  await _go(tester, '/invoices/customer/$id');
  final listed = find.byKey(const ValueKey('customer-page-invoice-$demoTwiceInvoiceId'));
  final desk = demo.read(deskCustomersPortProvider);
  final row = (await desk.read(demoFirstSpaceId)).customers.where((c) => c.memberId == id).firstOrNull;
  final booked = await desk.bookingsOf(demoFirstSpaceId, id);
  return (
    passes: row?.holdings?.length ?? 0,
    classes: booked.length,
    invoices: listed.evaluate().length,
  );
}

/// Brings a list of customers with one line, her e-mail address, checks it and opens the page of the file.
/// Answers whom the line names, in their order.
Future<List<String>> _bringHer(WidgetTester tester, ProviderContainer demo, String mark) async {
  final files = demo.read(takeOnRepositoryProvider);
  final file = TakeOnFile(
    kind: TakeOnKind.customers,
    name: '$mark.xlsx',
    sha256: mark,
    lines: const [
      TakeOnLine(4, {'key': '1', 'last_name': 'Delorme-Roy', 'email': 'MARGAUX.delorme@example.test'}),
    ],
  );
  final id = (await files.stage(demoFirstSpaceId, file, requestId: mark)).batchId;
  await files.check(demoFirstSpaceId, id);
  // the task that brings a file reads the list of files again, which this goes past
  demo.invalidate(takeOnBatchesProvider(demoFirstSpaceId));
  await _go(tester, Routes.takeOnFile(id));
  final line = (await files.allLines(demoFirstSpaceId, id)).single;
  expect(line.verdict, TakeOnVerdict.accepted, reason: 'a line that is marked is added like every other');
  return [for (final hit in line.remarks) hit.id];
}

void main() {
  testWidgets('the example opens her record from the desk, where the other one is offered to join', (tester) async {
    tester.view.physicalSize = const Size(1440, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root.read(pendingDemoLinkProvider.notifier).hold(_example.link);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await tester.pumpAndSettle();
    expect(_example.task, 'Join two records');
    expect(_example.context, 'Margaux Delorme · Probably the same');
    final demo = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    expect(
      demo.read(routerProvider).routerDelegate.currentConfiguration.uri.toString(),
      Routes.moneyCustomer(demoTwiceAtDeskId),
    );
    await pressKey(tester, 'record-join-open');
    expect(find.byKey(const ValueKey('record-join-choice-$demoTwiceCustomerId')), findsOneWidget);
  });

  testWidgets('a Demo opened in any other way has her once, with her pass, her class and her invoice', (tester) async {
    final demo = await _open(tester, link: DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/reserve'}));
    final customers = await demo.read(billingCustomerRepositoryProvider).fetch(demoFirstSpaceId);
    expect([for (final c in customers) if (c.draft.lastName == 'Delorme') c.subjectId], [demoTwiceAtDeskId]);
    final shown = await _shows(tester, demo, demoTwiceAtDeskId);
    expect((shown.passes, shown.classes, shown.invoices), (1, 1, 1));
  });

  testWidgets('her e-mail address in the form of a new customer finds both records', (tester) async {
    await _open(tester);
    await pressKey(tester, 'billing-customer-add');
    await leaveField(tester, 'billing-customer-email', 'margaux.delorme@example.test');
    expect(find.text('Probably the same'), findsWidgets);
    expect(find.byKey(const ValueKey('already-here-take-$demoTwiceCustomerId')), findsOneWidget);
    expect(find.byKey(const ValueKey('already-here-take-$demoTwiceAtDeskId')), findsOneWidget);
  });

  testWidgets('a visitor joins the two, finds pass, class and invoice with the one that stays, and separates them', (tester) async {
    final demo = await _open(tester);
    final before = (await _shows(tester, demo, demoTwiceCustomerId), await _shows(tester, demo, demoTwiceAtDeskId));
    expect((before.$1.passes, before.$1.classes, before.$1.invoices), (0, 0, 0));
    expect((before.$2.passes, before.$2.classes, before.$2.invoices), (1, 1, 1));

    // from the record that goes: choose the other, read the comparison, join
    await _go(tester, Routes.moneyCustomer(demoTwiceAtDeskId));
    await pressKey(tester, 'record-join-open');
    await pressKey(tester, 'record-join-choice-$demoTwiceCustomerId');
    await pressKey(tester, 'record-join-stays-$demoTwiceCustomerId');
    expect(find.textContaining('1 pass'), findsWidgets);
    expect(find.textContaining('1 coming class'), findsWidgets);
    expect(find.byKey(const ValueKey('record-join-field-city')), findsOneWidget);
    await pressKey(tester, 'record-join-confirm');
    expect(find.byKey(const ValueKey('record-join-confirm')), findsNothing);

    final joined = await _shows(tester, demo, demoTwiceCustomerId);
    expect((joined.passes, joined.classes, joined.invoices), (1, 1, 1));

    // the old link says where the record went and leads there
    await _go(tester, Routes.moneyCustomer(demoTwiceAtDeskId));
    await pressKey(tester, 'record-went-into-open');
    final way = find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('record-separate-joining-'));
    await tester.ensureVisible(way);
    await tester.tap(way);
    await tester.pumpAndSettle();
    await pressKey(tester, 'record-separate-confirm');

    final after = (await _shows(tester, demo, demoTwiceCustomerId), await _shows(tester, demo, demoTwiceAtDeskId));
    expect((after.$1.passes, after.$1.classes, after.$1.invoices), (0, 0, 0));
    expect((after.$2.passes, after.$2.classes, after.$2.invoices), (1, 1, 1));
  });

  testWidgets('"Reset the demo" after the joining brings both records back, to be joined again', (tester) async {
    Future<List<String>> hers() async {
      final demo = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
      final customers = await demo.read(billingCustomerRepositoryProvider).fetch(demoFirstSpaceId);
      return [for (final c in customers) if (c.draft.lastName == 'Delorme') c.subjectId];
    }

    final demo = await _open(tester);
    expect(await hers(), unorderedEquals([demoTwiceCustomerId, demoTwiceAtDeskId]));
    final joinings = demo.read(recordJoiningsProvider);
    final way = (await joinings.preview(demoFirstSpaceId, one: demoTwiceCustomerId, other: demoTwiceAtDeskId)).oneStays;
    await joinings.join(
      demoFirstSpaceId,
      stays: demoTwiceCustomerId,
      goes: demoTwiceAtDeskId,
      revision: way.revision,
      requestId: 'join-her',
    );
    expect(await hers(), [demoTwiceCustomerId]);

    await tester.tap(find.byKey(DemoControls.resetKey));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(DemoControls.resetConfirmKey));
    await tester.pumpAndSettle();
    expect(await hers(), unorderedEquals([demoTwiceCustomerId, demoTwiceAtDeskId]));
    // the example stands where it stood: her record from the desk, with the other one offered to join
    await pressKey(tester, 'record-join-open');
    expect(find.byKey(const ValueKey('record-join-choice-$demoTwiceCustomerId')), findsOneWidget);
  });

  testWidgets('a file with her e-mail address names both records, and after the joining only the one that stays', (tester) async {
    final demo = await _open(tester);
    expect(await _bringHer(tester, demo, 'before'), unorderedEquals([demoTwiceCustomerId, demoTwiceAtDeskId]));
    expect(find.textContaining('Margaux DELORME is here already: customer'), findsNWidgets(2));

    final joinings = demo.read(recordJoiningsProvider);
    final way = (await joinings.preview(demoFirstSpaceId, one: demoTwiceCustomerId, other: demoTwiceAtDeskId)).oneStays;
    await joinings.join(
      demoFirstSpaceId,
      stays: demoTwiceCustomerId,
      goes: demoTwiceAtDeskId,
      revision: way.revision,
      requestId: 'join-her',
    );
    expect(await _bringHer(tester, demo, 'after'), [demoTwiceCustomerId]);
    expect(find.textContaining('Margaux DELORME is here already: customer'), findsOneWidget);

    // whoever is named can be opened
    await tester.tap(find.byKey(const ValueKey('take-on-remark-4-0')));
    await tester.pumpAndSettle();
    expect(GoRouter.of(tester.element(find.byType(Scaffold).last)).state.uri.toString(), Routes.moneyCustomer(demoTwiceCustomerId));
  });
}
