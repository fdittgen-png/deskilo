// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo answers which businesses know its visitor from what it already holds, for the persona looked through, and
// builds no business for it.
import 'package:deskilo/core/demo/data/me/demo_business_capacities.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/me/domain/business_capacities.dart';
import 'package:deskilo/features/me/domain/visibility.dart';
import 'package:deskilo/features/me/providers/business_capacities_provider.dart';
import 'package:deskilo/features/me/providers/me_money_ports.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The capacities of the business [name] in the live space, as "kind state".
List<String> _of(List<KnowingBusiness> all, String name) => [
  for (final b in all)
    if (b.name == name && !b.testSide)
      for (final c in b.capacities) '${c.kind.name} ${c.state.name}',
];

void main() {
  test('the visitor is known as a member, and where they read invoices', () {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.owner);
    final ada = demoKnowingBusinesses(fixture);
    expect(_of(ada, 'Atelier du Marché'), ['member holds', 'billing holds']);
    expect(_of(ada, 'Kessler Conseil'), ['billing holds']);
    // the test side of the main space is a business of its own in the list, and says so
    expect(ada.where((b) => b.testSide), hasLength(1));
    // each business once
    expect(ada.map((b) => b.workspaceId).toSet(), hasLength(ada.length));

    fixture.becomePersona(DemoPersona.member);
    final bruno = demoKnowingBusinesses(fixture);
    expect(_of(bruno, 'Atelier du Marché'), ['member holds']);
    expect(_of(bruno, 'Épicerie du Marché'), ['member holds']);
    // read from the rows alone: nothing but the main space stands
    expect(fixture.builtSpaces, {DemoSpaceKey.home});
  });

  test('an access given back stays in the list, ended', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.owner);
    final access = fixture.stores.home.billingAccess;
    for (final held in access.acceptedBy(fixture.profiles.myUserId)) {
      await access.revoke(held.grant.id);
    }
    final kessler = demoKnowingBusinesses(
      fixture,
    ).singleWhere((b) => b.name == 'Kessler Conseil');
    expect(kessler.capacities.single.state, BusinessCapacityState.ended);
    expect(kessler.capacities.single.until, isNotNull);
  });

  test('Me reads it through the same port as in a real space', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.owner);
    final container = ProviderContainer(overrides: [...demoOverrides(fixture)]);
    addTearDown(container.dispose);
    // the account is known first, as it is once a page of Me stands
    container.listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
    final read = await container.read(businessCapacitiesProvider.future);
    final home = read.firstWhere((b) => b.name == 'Atelier du Marché');
    expect(home.parts, contains(VisibilityField.identity));
    // reading invoices is not being a member: nothing of the profile goes there
    expect(read.singleWhere((b) => b.name == 'Kessler Conseil').parts, isEmpty);
    expect(fixture.builtSpaces, {DemoSpaceKey.home});
  });

  test('each act is answered from what the Demo holds, and touches only its own capacity', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.owner);
    final container = ProviderContainer(overrides: [...demoOverrides(fixture)]);
    addTearDown(container.dispose);
    container.listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
    // held, as the open page holds it, so a read is not dropped while it runs
    container.listen(businessCapacitiesProvider, (_, _) {});
    Future<List<KnowingBusiness>> read() => container.refresh(businessCapacitiesProvider.future);
    final home = (await read()).firstWhere((b) => b.name == 'Atelier du Marché' && !b.testSide).workspaceId;

    final refs = await container.refresh(personalWorkspaceRefsProvider.future);
    final grant = refs.billingSources.singleWhere((g) => g.workspaceId == home);
    // the invoices of the business are read, not "not known"
    expect(await container.read(openInvoicesAtProvider)(home), isNonNegative);
    expect(await container.read(endBillingAccessProvider)(grant.grantId), isTrue);
    expect(_of(await read(), 'Atelier du Marché'), ['member holds', 'billing ended']);
    expect(_of(await read(), 'Kessler Conseil'), ['billing holds']);

    await container.read(meActionsProvider).leave(home, isOwner: false);
    expect(_of(await read(), 'Atelier du Marché'), ['member ended', 'billing ended']);
    // the next person looked through left nothing
    fixture.becomePersona(DemoPersona.member);
    expect(_of(await read(), 'Atelier du Marché'), ['member holds']);
  });
}
