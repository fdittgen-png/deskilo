// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever is billed has a name: a customer whose member row carries none is
// named by what it is billed as, in the shared map, and so in the notices and
// the lists built from it. A real name is never replaced, recording mode hides
// these names too, and whoever may not read the customers sees what they saw.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The Demo with [extra] on top, its business open.
  Future<(ProviderContainer, String)> open([List<Override> extra = const []]) async {
    final container = ProviderContainer(overrides: [...demoOverrides(DemoFixture.build()), ...extra])
      ..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    final workspace = await container.read(currentWorkspaceProvider.future);
    return (container, workspace!.id);
  }

  /// A customer billed as "Atelier Plume", whose member row has no name.
  Future<String> plume(ProviderContainer container, String workspaceId) => container
      .read(billingCustomerRepositoryProvider)
      .create(workspaceId, const BillingPartyDraft(company: 'Atelier Plume', countryCode: 'FR'), requestId: 'plume');

  test('a member without a name is named by its billing party, in the map and in the notices', () async {
    final (container, workspaceId) = await open();
    final id = await plume(container, workspaceId);
    expect((await container.read(memberNamesProvider.future))[id], 'Atelier Plume');
    expect((await container.read(eventNamesProvider.future))[id], 'Atelier Plume');
  });

  test('a name a member has is never replaced, and an empty one names nobody', () async {
    final fixture = DemoFixture.build();
    final (demo, _) = await open();
    final workspace = await demo.read(currentWorkspaceProvider.future);
    // a customer's row among the members has no name of its own
    final own = {...await fixture.workspaces.fetchMemberNames(workspace!.id)}
      ..removeWhere((_, name) => name.isEmpty);
    final container = ProviderContainer(overrides: [
      workspaceRepositoryProvider.overrideWithValue(fixture.workspaces),
      currentWorkspaceProvider.overrideWith((ref) async => workspace),
      recordingPrivacyProvider.overrideWithValue(false),
      memberNameSourcesProvider.overrideWithValue([
        (ref) => (_) async => {for (final id in own.keys) id: 'Somebody else', 'nobody': ' '},
        (ref) => (_) async => throw StateError('no answer'),
        (ref) => (_) async => {'nameless': 'Atelier Plume'},
      ]),
    ]);
    addTearDown(container.dispose);
    final names = await container.read(memberNamesProvider.future);
    expect(own, isNotEmpty);
    expect({for (final id in own.keys) id: names[id]}, own);
    expect(names.containsKey('nobody'), isFalse);
    expect(names['nameless'], 'Atelier Plume', reason: 'a source that cannot be read leaves the others');
  });

  test('recording mode hides the names of the customers as well', () async {
    final (container, workspaceId) = await open([recordingPrivacyProvider.overrideWithValue(true)]);
    final id = await plume(container, workspaceId);
    final shown = (await container.read(memberNamesProvider.future))[id];
    expect(shown, isNotEmpty);
    expect(shown, isNot(contains('Plume')));
  });

  test('whoever may not read the customers keeps the names of before and asks nothing', () async {
    final (container, workspaceId) = await open([billingCustomersReadableProvider.overrideWithValue(false)]);
    final id = await plume(container, workspaceId);
    // the row of the customer stands among the members and names nobody
    expect((await container.read(memberNamesProvider.future))[id] ?? '', isEmpty);
  });

  test('the names come to rest: once read, nothing reads them again by itself', () async {
    final (container, _) = await open();
    var answers = 0;
    container.listen(memberNamesProvider, (_, next) {
      if (next is AsyncData && !next.isLoading) answers++;
    });
    await container.read(memberNamesProvider.future);
    for (var i = 0; i < 20; i++) {
      await container.pump();
    }
    expect(answers, 1);
  });

  test('a right granted later brings the names of the customers', () async {
    final rights = StateProvider<bool>((ref) => false);
    final (container, workspaceId) = await open([
      billingCustomersReadableProvider.overrideWith((ref) => ref.watch(rights)),
    ]);
    final id = await plume(container, workspaceId);
    container.listen(memberNamesProvider, (_, _) {});
    expect((await container.read(memberNamesProvider.future))[id] ?? '', isEmpty);
    container.read(rights.notifier).state = true;
    await container.pump();
    expect((await container.read(memberNamesProvider.future))[id], 'Atelier Plume');
  });

  test('without the right or without the feature the customers are not readable', () {
    bool readable(Set<WorkspacePermission> rights, Set<WorkspaceFeature> features) {
      final container = ProviderContainer(overrides: [
        myPermissionsProvider.overrideWithValue(rights),
        enabledFeaturesSyncProvider.overrideWithValue(features),
      ]);
      addTearDown(container.dispose);
      return container.read(billingCustomersReadableProvider);
    }

    const on = {WorkspaceFeature.billingCustomers};
    expect(readable({WorkspacePermission.issueInvoices}, on), isTrue);
    expect(readable({WorkspacePermission.issueInvoices}, const {}), isFalse);
    expect(readable(const {}, on), isFalse);
  });

  test('a customer added later has its name once the list is read again', () async {
    final (container, workspaceId) = await open();
    await container.read(memberNamesProvider.future);
    container.listen(billingCustomersProvider(workspaceId), (_, _) {});
    await container.read(billingCustomersProvider(workspaceId).future);
    final id = await plume(container, workspaceId);
    container.invalidate(billingCustomersProvider(workspaceId));
    await container.read(billingCustomersProvider(workspaceId).future);
    await container.pump();
    expect((await container.read(memberNamesProvider.future))[id], 'Atelier Plume');
  });
}
