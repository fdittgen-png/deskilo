// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Address and tax details" on a customer of the desk: the billing record of a customer, the profile the business keeps for
// a client without an account, one sentence for a person with an account, and nothing for a reader who may save neither.
import 'package:deskilo/app/session_customer_details.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_desk_customers.dart';
import 'package:deskilo/features/sessions/domain/session_desk_customers.dart';
import 'package:deskilo/features/sessions/presentation/session_customer_pane.dart';
import 'package:deskilo/features/sessions/providers/session_desk_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/managed_identity_read.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _entry = ValueKey('desk-customer-details');
const _own = ValueKey('desk-customer-details-own');
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
const _boss = Member(id: 'm-boss', workspaceId: 'ws-1', userId: 'u-boss', isOwner: true, isAdmin: true, status: MemberStatus.active);
const _tom = Member(id: 'm-tom', workspaceId: 'ws-1', userId: '', isAdmin: false, isOwner: false, status: MemberStatus.active);

/// The pane of [customer] at the desk, with [details] where the app puts it.
Widget _inPane(DeskCustomer customer, Widget details) => DeskCustomerPane(
  workspaceId: 'ws-1',
  customer: customer,
  invoicesOf: (_) => const SizedBox.shrink(),
  details: details,
);

/// Shows the pane for [customer] to a reader who may keep the billing customers ([bills]) and runs the members ([admin]);
/// [refused] is a client whose profile the reader is not named for. How often the desk was told of a save is in the list.
Future<List<String>> _pump(
  WidgetTester tester,
  DeskCustomer customer, {
  bool bills = true,
  bool admin = true,
  bool refused = false,
  Size size = const Size(390, 800),
  Locale locale = const Locale('en'),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seen = <String>[];
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: _inPane(
            customer,
            SessionCustomerDetails(workspaceId: 'ws-1', customer: customer, onSaved: () => seen.add('saved')),
          ),
        ),
      ),
      GoRoute(
        path: Routes.membersManaged,
        builder: (context, state) {
          seen.add('profile ${state.uri.queryParameters['member']}');
          return TextButton(onPressed: () => context.pop(), child: const Text('done'));
        },
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.sessions,
          WorkspaceFeature.billingCustomers,
          WorkspaceFeature.managedProfiles,
        }),
        billingCustomersReadableProvider.overrideWithValue(true),
        myPermissionsProvider.overrideWithValue({if (bills) WorkspacePermission.manageBillingCustomers, WorkspacePermission.manageServices}),
        deskCustomersPortProvider.overrideWithValue(
          InMemoryDeskCustomers(DeskCustomers(scope: DeskCustomerScope.all, customers: [customer])),
        ),
        mayManageBillingCustomersProvider.overrideWithValue(bills),
        billingCustomersProvider.overrideWith((ref, _) async => const [_lumi]),
        billingCustomersWithOneTimeProvider.overrideWith((ref, _) async => const [_lumi]),
        myMemberProvider.overrideWith((ref) async => admin ? _boss : _boss.copyWith(isOwner: false, isAdmin: false)),
        workspaceMembersProvider.overrideWith((ref) async => const [_boss, _tom]),
        managedIdentityProvider.overrideWith(
          (ref, _) async =>
              refused ? const ManagedIdentityRead.refused() : const ManagedIdentityRead.loaded(PersonalInfo.empty),
        ),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)),
          child: child!,
        ),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return seen;
}

const _customer = DeskCustomer(memberId: 'c-1', name: 'Atelier Lumi');
const _client = DeskCustomer(memberId: 'm-tom', name: 'Tom Berg');
const _account = DeskCustomer(memberId: 'm-lea', name: 'Lea Winter', hasAccount: true);

void main() {
  testWidgets('the billing record of a customer opens', (tester) async {
    await _pump(tester, _customer);
    await tester.tap(find.byKey(_entry));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('billing-customer-save')), findsOneWidget);
  });

  testWidgets('the profile kept for a client without an account opens, and the desk reads the name again', (tester) async {
    final seen = await _pump(tester, _client);
    await tester.tap(find.byKey(_entry));
    await tester.pumpAndSettle();
    expect(seen, ['profile m-tom']);
    await tester.tap(find.text('done'));
    await tester.pumpAndSettle();
    expect(seen.last, 'saved');
  });

  testWidgets('a person with an account keeps their own address: one sentence, no form', (tester) async {
    await _pump(tester, _account);
    expect(find.byKey(_entry), findsNothing);
    expect(find.text(_en.deskCustomerDetailsOwn), findsOneWidget);
  });

  testWidgets('a reader who may save neither sees nothing', (tester) async {
    for (final customer in [_customer, _client, _account]) {
      await _pump(tester, customer, bills: false, admin: false);
      expect(find.byKey(_entry), findsNothing, reason: customer.name);
      expect(find.byKey(_own), findsNothing, reason: customer.name);
      await tester.pumpWidget(const SizedBox());
    }
    await _pump(tester, _client, refused: true);
    expect(find.byKey(_entry), findsNothing, reason: 'the profile names other keepers');
  });

  testWidgets('it holds in German at every width with larger text', (tester) async {
    for (final width in [390.0, 768.0, 1440.0]) {
      for (final customer in [_customer, _account]) {
        await _pump(tester, customer, size: Size(width, 800), locale: const Locale('de'));
        expect(tester.takeException(), isNull, reason: '${customer.name} at $width');
        await tester.pumpWidget(const SizedBox());
      }
    }
  });
}
