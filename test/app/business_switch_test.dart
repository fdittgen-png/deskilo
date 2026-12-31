// SPDX-License-Identifier: AGPL-3.0-or-later
//
// After a change of business nothing of the business before is offered as if
// it were the new one's: the form that copies a list waits for the new list,
// and every provider that lives on says it is reading again. An edit of the
// business's own row reads none of its lists again.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/settings_repository.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/settings/settings.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/line_unit.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_order_page.dart';
import 'package:deskilo/features/money/presentation/screens/purchase_orders_screen.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/payment_term_profile_providers.dart';
import 'package:deskilo/features/money/providers/pickable_units_provider.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/providers/default_level_controller.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/profile/providers/profile_providers.dart';
import 'package:deskilo/features/reservations/providers/default_period_controller.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show ProviderBase;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../helpers/lint/business_providers.dart';
import '../helpers/mock_providers.dart';
import '../helpers/screens/purchase_orders_app.dart';

/// The business [id], named [name].
Workspace _business(String id, {String name = 'Business'}) => Workspace(
  id: id,
  name: name,
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'Europe/Paris',
  inviteCode: 'CODE$id',
);

/// The session opens in ws-a.
class _InA extends ActiveWorkspaceId {
  @override
  Future<String?> build() async => 'ws-a';
}

/// A catalogue of its own for each business, named after it; the answer for
/// ws-b waits for [answerB]. Counts what it is asked.
class _Catalogues implements CommercialTermsRepository {
  final answerB = Completer<void>();
  final asked = <String>[];

  @override
  Future<List<ServiceItem>> fetchServices(String workspaceId, {bool includeInactive = false}) async {
    asked.add(workspaceId);
    if (workspaceId == 'ws-b') await answerB.future;
    return [
      ServiceItem(
        id: 'item-$workspaceId',
        workspaceId: workspaceId,
        name: 'Item of $workspaceId',
        priceCents: 100,
        active: true,
      ),
    ];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Every provider that lives on, answers later and follows the open business,
/// by the name the source gives it. The first test below compares the names
/// with the source, both ways.
final Map<String, ProviderBase<AsyncValue<Object?>>> _followers = {
  'activeWorkspaceIdProvider': activeWorkspaceIdProvider,
  'billingRulesProvider': billingRulesProvider,
  'bookingGranularityProvider': bookingGranularityProvider,
  'creditNoteRefundsProvider': creditNoteRefundsProvider,
  'currentSettingsCaptureProvider': currentSettingsCaptureProvider,
  'currentSettingsProvider': currentSettingsProvider,
  'currentWorkspaceProvider': currentWorkspaceProvider,
  'defaultPeriodProvider': defaultPeriodProvider,
  'devModeProvider': devModeProvider,
  'documentPaymentTermProfilesProvider': documentPaymentTermProfilesProvider,
  'dunningHoldsProvider': dunningHoldsProvider,
  'dunningRulesProvider': dunningRulesProvider,
  'eInvoiceGatewayProvider': eInvoiceGatewayProvider,
  'enabledFeaturesProvider': enabledFeaturesProvider,
  'eventNamesProvider': eventNamesProvider,
  'feeBandsProvider': feeBandsProvider,
  'invoiceMatchesProvider': invoiceMatchesProvider,
  'invoicePdfTemplateProvider': invoicePdfTemplateProvider,
  'invoiceRemindersProvider': invoiceRemindersProvider,
  'invoiceTransmissionsProvider': invoiceTransmissionsProvider,
  'invoicesProvider': invoicesProvider,
  'invoicingOverviewProvider': invoicingOverviewProvider,
  'joinedRecordsProvider': joinedRecordsProvider,
  'levelBackgroundProvider': levelBackgroundProvider('level-1'),
  'levelsProvider': levelsProvider,
  'memberNamesProvider': memberNamesProvider,
  'myAccountProvider': myAccountProvider,
  'myJoinedRecordsProvider': myJoinedRecordsProvider,
  'myMemberProvider': myMemberProvider,
  'myNotesProvider': myNotesProvider,
  'privacyNoticesProvider': privacyNoticesProvider,
  'reportImageBytesProvider': reportImageBytesProvider('logo.png'),
  'selectedLevelIdProvider': selectedLevelIdProvider,
  'servicesProvider': servicesProvider,
  'subscriptionLevelsProvider': subscriptionLevelsProvider,
  'targetLevelsProvider': targetLevelsProvider,
  'targetNamesProvider': targetNamesProvider,
  'unreadNoteCountProvider': unreadNoteCountProvider,
  'unreadNoteIdsProvider': unreadNoteIdsProvider,
  'vatRatesProvider': vatRatesProvider,
  'workspaceContextProvider': workspaceContextProvider,
  'workspaceEmblemProvider': workspaceEmblemProvider,
  'workspaceMembersProvider': workspaceMembersProvider,
  'workspaceRoleAssignmentsProvider': workspaceRoleAssignmentsProvider,
  'workspaceRolesProvider': workspaceRolesProvider,
};

/// Those asked for with a key that names the business or the one file: the
/// answer under the key of ws-a is never shown for ws-b.
const _keyed = {
  'businessMovedProvider': 'the id of the business',
  'memberAvatarProvider': 'the path of the photo',
  'planImageProvider': 'the id of the image',
  'sessionPlanDraftProvider': 'the id of the business',
  'workspaceClockProvider': 'the id of the business',
  'sessionProductsProvider': 'the id of the business',
  'sessionRoomsProvider': 'the id of the business',
  'sessionTimetableBookedAheadProvider': 'the ids of the business and of the entry',
  'sessionTimetableProvider': 'the id of the business',
  'sessionWeeksAheadProvider': 'the id of the business',
};

/// Those that may still show the answer of before while they read again, each
/// with its reason. More than ten would be a rule, not an exception.
const _keepsTheOneBefore = {
  'calendarFilesProvider': 'the command that writes a calendar file: it holds no answer, it reads the names when the file is saved',
  'personalSettingsProvider': 'the language and the theme the person chose: the app would jump to the defaults and back',
  'homePushAllowedProvider': 'whether the own server gets this device: opening a business on another server changes nothing of it',
  'pushWantedProvider': 'whether the device needs the push transport at all: it holds nothing of a business',
  'pushBootstrapProvider': 'the push service of the device, started once per run: it holds nothing of a business',
};

/// Those an edit of the business's own row does read again, each with its
/// reason: none of them is a list of the business.
const _readAgainOnAnEdit = {
  'billingRulesProvider': 'the row holds when the automatic invoices run',
  'bookingGranularityProvider': 'the row says how finely places are booked',
  'currentWorkspaceProvider': 'the row',
  'defaultPeriodProvider': 'the half of the day follows the granularity',
  'dunningRulesProvider': 'the row holds when reminders are sent',
  'enabledFeaturesProvider': 'the row says what is switched on',
  'invoicePdfTemplateProvider': 'the row holds the layout of the invoice',
  'subscriptionLevelsProvider': 'the row holds the subscription levels on offer',
  'workspaceContextProvider': 'the row holds the time zone and the opening hours the context captures',
  'workspaceEmblemProvider': 'the row says whether there is a picture, which another device may have changed',
};

/// Those of the above without a settled answer while the row is read: their
/// input is read again, which looks like a change of business until it
/// answers. A form that is already filled therefore does not wait for them.
const _unsettledOnAnEdit = {
  'currentWorkspaceProvider',
  'defaultPeriodProvider',
  'enabledFeaturesProvider',
  'workspaceEmblemProvider',
};

/// Two businesses with everything switched on; counts who asks for a list.
class _TwoBusinesses extends FakeWorkspaceRepository {
  _TwoBusinesses() : super.withWorkspace() {
    final everything = {for (final f in WorkspaceFeature.values) f.name: true};
    final first = workspaces.single.copyWith(featureFlags: everything);
    workspaces
      ..clear()
      ..addAll([first, first.copyWith(id: 'ws-2', name: 'Second')]);
  }

  /// The business each request for the members named.
  final membersAsked = <String>[];

  @override
  Future<List<Member>> fetchMembers(String workspaceId) {
    membersAsked.add(workspaceId);
    return super.fetchMembers(workspaceId);
  }
}

/// Counts the requests for the levels, by business.
class _CountedPlans extends FakeFloorPlanRepository {
  final levelsAsked = <String>[];

  @override
  Future<List<Level>> fetchLevels(String workspaceId) {
    levelsAsked.add(workspaceId);
    return super.fetchLevels(workspaceId);
  }
}

/// The settings the app ships, none of them changed by a business.
FakeSettingsRepository _settings() => FakeSettingsRepository([
  for (final row in jsonDecode(File('assets/instance/settings_registry.json').readAsStringSync()) as List<dynamic>)
    SettingDefinition.fromJson(row),
]);

/// The app's session with every follower listened to, settled in ws-1.
Future<ProviderContainer> _sessionInFirst(_TwoBusinesses businesses, _CountedPlans plans) async {
  final container = ProviderContainer(
    overrides: [
      ...standardTestOverrides(workspace: businesses, floorPlan: plans, auth: FakeAuthRepository.signedIn()),
      settingsRepositoryProvider.overrideWithValue(_settings()),
    ],
  );
  addTearDown(container.dispose);
  for (final p in _followers.values) {
    container.listen(p, (_, _) {});
  }
  await _settle(container);
  expect(container.read(activeWorkspaceIdProvider).value, 'ws-1');
  expect(_unsettled(container), isEmpty, reason: 'without an answer in ws-1 the change below would prove nothing');
  return container;
}

/// Lets every read under way answer.
Future<void> _settle(ProviderContainer container) async {
  for (var i = 0; i < 40; i++) {
    await Future<void>.delayed(Duration.zero);
    await container.pump();
  }
}

/// Whether [read] may be shown as the open business's own. Not `settled != null`:
/// null is an answer too.
bool _isSettled(AsyncValue<Object?> read) => read.hasValue && !read.isReloading && !read.hasError;

/// The followers that have no answer to show.
List<String> _unsettled(ProviderContainer container) => [
  for (final MapEntry(key: name, value: provider) in _followers.entries)
    if (!_isSettled(container.read(provider))) name,
];

void main() {
  final declared = businessProviders();
  final alive = {
    for (final p in declared.values)
      if (p.kept && p.async) p.name,
  };

  test('every provider of a business that lives on is guarded here', () {
    expect(alive, isNotEmpty);
    expect(
      {..._followers.keys, ..._keyed.keys, ..._keepsTheOneBefore.keys},
      alive,
      reason:
          'A provider that lives on and follows the open business goes into _followers. '
          'It goes into _keyed when its key names the business, into _keepsTheOneBefore only with a reason.',
    );
    expect(_keepsTheOneBefore.length, lessThanOrEqualTo(10));
  });

  test('after a change of business no answer of the one before is settled', () async {
    final container = await _sessionInFirst(_TwoBusinesses(), _CountedPlans());
    container.read(activeWorkspaceIdProvider.notifier).activate('ws-2');

    // At once: all but the choice itself read again.
    expect(_followers.keys.toSet().difference(_unsettled(container).toSet()), {'activeWorkspaceIdProvider'});
    expect(container.read(activeWorkspaceIdProvider).value, 'ws-2');

    // From then on, after each step: whoever has an answer took it from
    // answers for ws-2, down to the business itself.
    for (var step = 0; step < 400; step++) {
      await Future<void>.value();
      final business = container.read(currentWorkspaceProvider);
      final waiting = _unsettled(container).toSet();
      for (final name in _followers.keys.where((n) => !waiting.contains(n) && n != 'activeWorkspaceIdProvider')) {
        expect(_isSettled(business) && business.value?.id == 'ws-2', isTrue, reason: '$name answered before ws-2 was read');
        expect(declared[name]!.reads.where(waiting.contains), isEmpty, reason: '$name answered from one that still reads');
      }
    }
    await _settle(container);
    expect(_unsettled(container), isEmpty);
  });

  test("an edit of the business's own row reads none of its lists again", () async {
    final businesses = _TwoBusinesses();
    final plans = _CountedPlans();
    final container = await _sessionInFirst(businesses, plans);
    final (members, levels) = (businesses.membersAsked.length, plans.levelsAsked.length);
    expect(members > 0 && levels > 0, isTrue, reason: 'both lists were asked for once');

    final readAgain = <String>{};
    final unsettled = <String>{};
    _followers.forEach((name, provider) {
      container.listen(provider, (_, now) {
        if (now.isLoading) readAgain.add(name);
        if (!_isSettled(now)) unsettled.add(name);
        expect(now.hasValue, isTrue, reason: '$name lost what it showed');
      });
    });
    businesses.workspaces[0] = businesses.workspaces[0].copyWith(name: 'New name', address: '1 rue Neuve, Lyon');
    invalidationFor('workspaces').providers.forEach(container.invalidate);
    await _settle(container);

    expect(container.read(currentWorkspaceProvider).value?.name, 'New name');
    expect(readAgain, _readAgainOnAnEdit.keys.toSet());
    expect(unsettled, _unsettledOnAnEdit, reason: 'every other one keeps its settled answer while the row is read');
    expect((businesses.membersAsked.length, plans.levelsAsked.length), (members, levels));
  });

  testWidgets('a new purchase order after a change of business offers the items of the new one only', (tester) async {
    tester.view.physicalSize = const Size(1200, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final suppliers = FakeSupplierRepository();
    await suppliers.save('ws-b', const SupplierDraft(name: 'Alpha'));
    final catalogues = _Catalogues();
    await tester.pumpWidget(
      purchaseOrdersApp([
        activeWorkspaceIdProvider.overrideWith(_InA.new),
        myWorkspacesProvider.overrideWith((ref) async => [_business('ws-a'), _business('ws-b')]),
        myMemberProvider.overrideWith((ref) async => null),
        myPermissionsProvider.overrideWithValue({WorkspacePermission.managePurchases}),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.purchaseOrders}),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        purchaseOrderRepositoryProvider.overrideWithValue(
          FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const [], now: () => DateTime(2026, 11, 4)),
        ),
        commercialTermsProvider.overrideWithValue(catalogues),
        vatRatesProvider.overrideWith((ref) async => const []),
        pickableUnitsProvider.overrideWith((ref, workspaceId) => const [LineUnit(code: 'piece')]),
      ]),
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(PurchaseOrdersScreen)));
    // Any page of ws-a read its items; they live on.
    await container.read(servicesProvider.future);

    container.read(activeWorkspaceIdProvider.notifier).activate('ws-b');
    GoRouter.of(tester.element(find.byType(PurchaseOrdersScreen))).go('/money/purchase-orders/new');
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(find.byType(PurchaseOrderPage), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-order-form')), findsNothing, reason: 'the items of ws-b are not there yet');

    catalogues.answerB.complete();
    await tester.pumpAndSettle();
    final picker = find.byKey(const ValueKey('purchase-order-item-0'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.text('Item of ws-b'), findsWidgets);
    expect(find.text('Item of ws-a'), findsNothing);
  });
}
