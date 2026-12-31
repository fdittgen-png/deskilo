// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the billing customers screen as a person uses it: the list reads
// as the seller's own, an add and an edit go through the editor and the command,
// a stale edit says so and keeps the sheet open, a person without the right
// reads a customer's record but has no door to change it, and a list that could
// not be read is not an empty one.
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _lumi = BillingParty(
  subjectId: 'c-1',
  revision: 2,
  capacity: 'business',
  draft: BillingPartyDraft(
    company: 'Atelier Lumi',
    street: '1 rue du Port',
    postalCode: '34120',
    city: 'Pezenas',
    countryCode: 'FR',
  ),
);

Future<(FakeBillingCustomerRepository, ProviderContainer)> _open(
  WidgetTester tester, {
  Set<WorkspacePermission>? permissions,
  bool seeded = true,
}) async {
  tester.view.physicalSize = const Size(900, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = FakeBillingCustomerRepository();
  await pumpApp(
    tester,
    const BillingCustomersScreen(),
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(repo),
      if (permissions != null)
        myPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  await tester.pumpAndSettle();
  final workspace = ProviderScope.containerOf(
    tester.element(find.byType(BillingCustomersScreen)),
  ).read(currentWorkspaceProvider).value!;
  if (seeded) {
    repo.seed(workspace.id, _lumi);
    ProviderScope.containerOf(
      tester.element(find.byType(BillingCustomersScreen)),
    ).invalidate(billingCustomersProvider(workspace.id));
    await tester.pumpAndSettle();
  }
  return (
    repo,
    ProviderScope.containerOf(
      tester.element(find.byType(BillingCustomersScreen)),
    ),
  );
}

/// #4639 -- an answer and a route's whole transition in fixed frames, never a settle (the file's settle budget).
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

void main() {
  testWidgets('the list shows the seller\'s customers and searches', (
    tester,
  ) async {
    await _open(tester);
    // what the page is for is said where there is nothing yet, not above the rows
    expect(find.text(_en.billingCustomersNoAccount), findsNothing);
    expect(find.text('Atelier Lumi'), findsOneWidget);
    expect(find.text('Pezenas'), findsOneWidget);
    expect(find.text(_en.billingCustomerBusiness), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('billing-customers-search')),
      'zzz',
    );
    await tester.pump();
    expect(find.text('Atelier Lumi'), findsNothing);
  });

  testWidgets('add: a missing name shows under its field and sends nothing; '
      'a named customer is saved and listed', (tester) async {
    final (repo, _) = await _open(tester, seeded: false);
    expect(find.text(_en.billingCustomersEmpty), findsOneWidget);
    expect(find.text(_en.billingCustomersNoAccount), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('billing-customer-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await tester.pumpAndSettle();
    expect(find.text(_en.billingCustomerNameNeeded), findsOneWidget);
    expect(repo.calls, isNot(contains('create')));

    await tester.enterText(
      find.descendant(
        of: find.byKey(const ValueKey('billing-customer-company')),
        matching: find.byType(EditableText),
      ),
      'Nordlicht GmbH',
    );
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('create'));
    expect(find.text('Nordlicht GmbH'), findsOneWidget);
  });

  testWidgets('the region is edited with the country-aware picker and asked again when the country changes (#4501)', (tester) async {
    final (repo, container) = await _open(tester, seeded: false);
    await tester.tap(find.byKey(const ValueKey('billing-customer-add')));
    await tester.pump(const Duration(seconds: 1));
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('billing-customer-company')), matching: find.byType(EditableText)),
      'Rossi SRL',
    );
    // France has no region to ask for; Italy asks for its province
    expect(find.byKey(const ValueKey('billing-customer-region')), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('billing-customer-country')), 'Ital');
    await tester.pump(const Duration(seconds: 1));
    // the form was still sliding in as the list opened: the app asks for one more frame, which puts the list beside the field
    expect(tester.binding.hasScheduledFrame, isTrue);
    await tester.pump();
    await tester.tap(find.textContaining('Italy').last);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const ValueKey('billing-customer-region')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await tester.pump(const Duration(seconds: 1));
    expect(repo.calls, isNot(contains('create')));
    expect(find.text('An address in this country needs its region.'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('billing-customer-region')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('billing-customer-region')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Agrigento').last);
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await tester.pump(const Duration(seconds: 1));
    expect(repo.calls, contains('create'));
    final workspace = container.read(currentWorkspaceProvider).value!;
    expect(repo.of(workspace.id).single.draft.subdivision, 'AG');
  });

  testWidgets('edit: a stale revision is refused in words, the sheet stays '
      'open and nothing is saved', (tester) async {
    final (repo, container) = await _open(tester);
    final workspace = container.read(currentWorkspaceProvider).value!;
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('billing-customer-edit')));
    await tester.pumpAndSettle();
    // Someone else edits it while the sheet is open.
    repo.of(workspace.id)[0] = BillingParty(
      subjectId: 'c-1',
      revision: 3,
      capacity: 'business',
      draft: _lumi.draft,
    );
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await tester.pumpAndSettle();
    expect(find.text(_en.billingCustomerStale), findsOneWidget);
    expect(find.byKey(const ValueKey('billing-customer-save')), findsOneWidget);
    expect(repo.of(workspace.id).single.revision, 3);

    // #4639 -- closed and opened again, as the refusal says: the current
    // record is the one edited, and the save goes through
    await tester.tap(find.byKey(const ValueKey('form-sheet-cancel')));
    await _frames(tester);
    if (find.byKey(const ValueKey('unsaved-changes-discard')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const ValueKey('unsaved-changes-discard')));
      await _frames(tester);
    }
    await tester.tap(find.byKey(const ValueKey('billing-customer-edit')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await _frames(tester);
    expect(find.text(_en.billingCustomerStale), findsNothing);
    expect(find.byKey(const ValueKey('billing-customer-save')), findsNothing, reason: 'saved');
    expect(repo.of(workspace.id).single.revision, 4);
  });

  // #4642 -- a customer added by mistake is archived, asked first, and taken back
  testWidgets('a customer is archived after a question, marked, and taken back', (tester) async {
    final (repo, container) = await _open(tester);
    final workspace = container.read(currentWorkspaceProvider).value!;
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-archive')));
    await _frames(tester);
    expect(find.text(_en.billingCustomerArchiveAsk('Atelier Lumi')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('end-role-cancel')));
    await _frames(tester);
    expect(repo.of(workspace.id).single.archived, isFalse, reason: 'kept: nothing changes');

    await tester.tap(find.byKey(const ValueKey('billing-customer-archive')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('end-role-confirm')));
    await _frames(tester);
    expect(repo.of(workspace.id).single.archived, isTrue);
    expect(repo.of(workspace.id), hasLength(1), reason: 'nothing is deleted');
    expect(find.byKey(const ValueKey('billing-customer-archived-note')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('billing-customer-archive')));
    await _frames(tester);
    expect(repo.of(workspace.id).single.archived, isFalse, reason: 'taken back without a question');
    expect(find.byKey(const ValueKey('billing-customer-archived-note')), findsNothing);
  });

  testWidgets('a member with a billing identity is marked and has no archive act', (tester) async {
    final (repo, container) = await _open(tester, seeded: false);
    final workspace = container.read(currentWorkspaceProvider).value!;
    repo
      ..seed(
        workspace.id,
        const BillingParty(subjectId: 'm-1', revision: 1, status: 'active', draft: BillingPartyDraft(company: 'Member Studio')),
      )
      ..seed(
        workspace.id,
        const BillingParty(subjectId: 'c-2', revision: 1, archived: true, draft: BillingPartyDraft(company: 'Test entry SARL')),
      );
    container.invalidate(billingCustomersProvider(workspace.id));
    await _frames(tester);
    expect(find.byKey(const ValueKey('billing-customer-member-m-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('billing-customer-archived-c-2')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-m-1')));
    await _frames(tester);
    expect(find.byKey(const ValueKey('billing-customer-archive')), findsNothing);
  });

  testWidgets('to a reader, the empty list does not ask to add one', (tester) async {
    await _open(tester, seeded: false, permissions: {WorkspacePermission.viewFinances});
    expect(find.text(_en.billingCustomersEmptyReader), findsOneWidget);
    expect(find.text(_en.billingCustomersEmpty), findsNothing);
  });

  // #4643 -- "Billed as" is the kit's choice control
  testWidgets('a new customer is billed as a business through its choice', (tester) async {
    final (repo, container) = await _open(
      tester,
      seeded: false,
      permissions: {WorkspacePermission.manageBillingCustomers, WorkspacePermission.issueInvoices},
    );
    await tester.tap(find.byKey(const ValueKey('billing-customer-add')));
    await _frames(tester);
    await tester.enterText(
      find.descendant(of: find.byKey(const ValueKey('billing-customer-company')), matching: find.byType(EditableText)),
      'Nordlicht GmbH',
    );
    await tester.ensureVisible(find.byKey(const ValueKey('billing-customer-capacity')));
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-capacity')));
    await _frames(tester);
    await tester.tap(find.text(_en.billingCustomerBusiness).last);
    await _frames(tester);
    await tester.tap(find.byKey(const ValueKey('billing-customer-save')));
    await _frames(tester);
    final workspace = container.read(currentWorkspaceProvider).value!;
    expect(repo.of(workspace.id).single.capacity, 'business');
  });

  testWidgets('without the right the list is there, a customer is read and no '
      'door changes it', (tester) async {
    await _open(tester, permissions: {WorkspacePermission.viewFinances});
    expect(find.text('Atelier Lumi'), findsOneWidget);
    expect(find.byKey(const ValueKey('billing-customer-add')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('billing-customer-row-c-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('billing-customer-title')), findsOneWidget);
    expect(find.text('1 rue du Port'), findsOneWidget);
    expect(find.text('34120'), findsOneWidget);
    expect(find.byKey(const ValueKey('billing-customer-edit')), findsNothing);
    expect(find.byKey(const ValueKey('billing-customer-link-c-1')), findsNothing);
    expect(find.byKey(const ValueKey('billing-customer-access-c-1')), findsNothing);
    expect(find.byKey(const ValueKey('billing-customer-save')), findsNothing);
  });

  testWidgets('a list that could not be read says so, offers a retry and is '
      'never shown as empty', (tester) async {
    final (repo, container) = await _open(tester, seeded: false);
    final id = container.read(currentWorkspaceProvider).value!.id;
    repo.failNext = http.ClientException('connection closed');
    container.invalidate(billingCustomersProvider(id));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.text(_en.billingCustomersEmpty), findsNothing);
    await tester.tap(find.byKey(const ValueKey('billing-customers-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    expect(find.text(_en.billingCustomersEmpty), findsOneWidget);
  });

  // #4628 -- a business that is not read is said with Try again, never a blank page under the bar
  testWidgets('the customers of a business that is not read show the failure, not a blank page', (tester) async {
    await pumpApp(
      tester,
      const BillingCustomersScreen(),
      overrides: [
        ...standardTestOverrides(),
        currentWorkspaceProvider.overrideWith((ref) async => throw StateError('no business')),
      ],
    );
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(ReadFailureBanner), findsOneWidget);
  });
}
