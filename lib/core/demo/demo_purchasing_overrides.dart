// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:deskilo/features/money/providers/company_lookup_providers.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/supplier_balance_provider.dart';
import 'package:deskilo/features/workspace/providers/settings_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;
import 'package:flutter_riverpod/misc.dart' show Override;

import 'data/company_lookup_repository.dart';
import 'data/demo_take_on_domain.dart' show InMemoryTakeOnRepository, takeOnExampleProvider, takeOnRepositoryProvider;
import 'data/purchase_approval_reads.dart';
import 'data/supplier_balance_repository.dart';
import 'demo_fixture.dart';
import 'demo_space_ids.dart' show demoFreelancerSpaceId, demoStudioSpaceId;
import 'demo_space_pick.dart';
import 'routing/demo_decision_facts.dart';
import 'routing/demo_routing_features.dart'
    show
        InMemoryAccountingExportProfiles,
        InMemoryChargeCodes,
        InMemoryExpenseCategories,
        InMemoryPaymentTermProfiles,
        InMemoryServiceCategories,
        InMemorySupplierContacts,
        InMemoryVatFilingProfiles,
        accountingExportProfileRepositoryProvider,
        chargeCodeRepositoryProvider,
        expenseCategoryRepositoryProvider,
        paymentTermProfileRepositoryProvider,
        purchaseRepositoryProvider,
        purchaseTaxRepositoryProvider,
        serviceCategoryRepositoryProvider,
        supplierContactRepositoryProvider,
        supplierRepositoryProvider,
        vatFilingProfileRepositoryProvider;
import 'routing/demo_take_on.dart';
import 'seed/demo_purchase_seed.dart';
import 'seed/demo_studio_activities.dart' show demoStudioActivities;

/// The space whose approvals are asked for; Leipzig has none to give.
String _approvalSpace(Ref ref) => switch (demoOpenSpace(ref)) {
  DemoSpaceKey.leipzig => '__unavailable__',
  final key => key.id,
};

String _approvalCurrency(Ref ref) => demoOpenSpace(ref).currency;

/// The rooms and the teachers the category [categoryId] of the business [ws] names as an activity, as its sheet left them.
({Set<String> roomIds, Set<String> practitionerIds}) demoActivityPlaces(Ref ref, String ws, String? categoryId) {
  final activity = switch (ref.read(serviceCategoryRepositoryProvider)) {
    final InMemoryServiceCategories all => all.held(ws).where((c) => c.id == categoryId).firstOrNull?.activity,
    _ => null,
  };
  return (roomIds: activity?.roomIds ?? const {}, practitionerIds: activity?.practitionerIds ?? const {});
}

/// Keep the supplier and purchase readers inside the same Demo fixture: each
/// space reads its own (#3797), the main space's [purchasing] when [spaces]
/// names none. [fixture] is the session a visitor's files write into; without
/// one a file is kept and nothing is made of it.
List<Override> demoPurchasingOverrides(
  DemoPurchasing purchasing, {
  DemoSpaces<DemoPurchasing>? spaces,
  DemoFixture? fixture,
}) {
  final DemoSpaces<DemoPurchasing> all = spaces ?? DemoSpaces((_) => purchasing);
  return [
    // #4512 -- the business's expense categories, kept in memory
    expenseCategoryRepositoryProvider.overrideWith((ref) => InMemoryExpenseCategories()),
    // #4529 -- the business's service categories, kept in memory; the freelancer's are what its projects are grouped under
    serviceCategoryRepositoryProvider.overrideWith((ref) {
      final id = demoOpenSpace(ref).id;
      return InMemoryServiceCategories.starter(
        id,
        id == demoFreelancerSpaceId ? const ['Consulting', 'Workshops', 'Training'] : const ['Desks', 'Rooms', 'Events'],
        activities: id == demoStudioSpaceId ? demoStudioActivities : const [],
      );
    }),
    // #4532 -- the business's accounting export profiles, kept in memory
    accountingExportProfileRepositoryProvider.overrideWith((ref) => InMemoryAccountingExportProfiles.starter(demoOpenSpace(ref).id)),
    // #4533 -- the business's VAT filing profiles, kept in memory: one for its own country
    vatFilingProfileRepositoryProvider.overrideWith((ref) => InMemoryVatFilingProfiles.starter(demoOpenSpace(ref).id, ref.watch(currentWorkspaceProvider).value?.countryCode ?? '')),
    supplierContactRepositoryProvider.overrideWith((ref) => InMemorySupplierContacts()),
    // the files a business brings from another system, and an example of each kind: none leaves the Demo
    takeOnRepositoryProvider.overrideWith(
      (ref) => fixture == null ? InMemoryTakeOnRepository() : DemoTakeOns.of(ref, fixture).files,
    ),
    takeOnExampleProvider.overrideWith((ref) => fixture == null ? null : DemoTakeOns.of(ref, fixture).example),
    // the business's kinds of delivery charge: freight that comes by itself, packing a person adds
    chargeCodeRepositoryProvider.overrideWith((ref) => InMemoryChargeCodes.starter()),
    // #4522 -- the business's payment-term profiles, kept in memory; #4051 its default is net 10, as its invoices fall due
    paymentTermProfileRepositoryProvider.overrideWith(
      (ref) => InMemoryPaymentTermProfiles.starter(demoOpenSpace(ref).id, netTen: true),
    ),
    supplierRepositoryProvider.overrideWith(
      (ref) => demoPickSpace(ref, all).suppliers,
    ),
    companyLookupRepositoryProvider.overrideWithValue(
      FakeCompanyLookupRepository(),
    ),
    purchaseRepositoryProvider.overrideWith((ref) {
      // #4857 -- watched, so the repository and the lists read through it follow the viewer and their rights
      final seesAll = ref.watch(maySeeAllPurchasesProvider);
      final me = ref.watch(myMemberProvider).value?.id;
      final purchases = demoPickSpace(ref, all).purchases
        ..mayDecide = ((workspaceId) =>
            ref.read(purchaseApprovalAccessProvider(workspaceId)))
        // who can decide is read at the decision, so a right given or taken meanwhile counts
        ..decisionFacts = ((workspaceId) => demoDecisionFacts(ref, workspaceId))
        ..onSoleDecision = ((actorId, record) => demoRecordSoleDecision(ref, actorId, record))
        ..onHoldEnded = ((actorId, payload) => demoRecordHoldEnded(ref, actorId, payload))
        // #4857 -- as the server's policy: all of them for finances or purchases rights, else the viewer's own (all
        // until the viewer is known; the repository is built again once they are)
        ..ownOnlyFor = (() => seesAll || me == null ? null : me)
        // read at the save, so a bill is edited only by who holds the bills right then, as the server asks it; the
        // right is named by its wire name, so the Demo takes no more of the workspace feature than it already does
        ..mayCaptureBills = ((_) => ref.read(myPermissionsProvider).any((p) => p.wireName == 'managePurchases'))
        // the categories the pickers offer are the ones a bill and a receipt are checked against, so a retired or
        // foreign pick is refused here as the server refuses it; a receipt keeps the text the server would keep
        ..expenseCategories = ((workspaceId) async => [
          for (final c in await ref.read(expenseCategoryRepositoryProvider).categories(workspaceId))
            (id: c.id, code: c.code, filed: c.filedText, retired: c.retired),
        ]);
      return purchases;
    }),
    purchaseTaxRepositoryProvider.overrideWith((ref) {
      ref.watch(purchaseRepositoryProvider);
      return demoPickSpace(ref, all).purchases.taxes;
    }),
    // the documents' own store answers what can be decided, from every page
    purchaseDecisionReadsProvider.overrideWith((ref) {
      ref.watch(purchaseRepositoryProvider);
      return demoPickSpace(ref, all).purchases;
    }),
    purchaseApprovalReadsProvider.overrideWith(
      (ref) => FakePurchaseApprovalReads(
        demoPickSpace(ref, all).purchases,
        allowedWorkspaceId: _approvalSpace(ref),
        spaceCurrency: _approvalCurrency(ref),
        thresholdUnits: (workspaceId) async {
          final settings = await ref
              .read(settingsRepositoryProvider)
              .load(workspaceId);
          return (settings.effective['purchase.single_approval_below_units']
                  as num)
              .toInt();
        },
      ),
    ),
    supplierBalanceRepositoryProvider.overrideWith(
      (ref) => FakeSupplierBalanceRepository(
        workspaceId: ref.watch(currentWorkspaceProvider).value?.id ?? 'ws-1',
        purchases: demoPickSpace(ref, all).purchases,
      ),
    ),
  ];
}
