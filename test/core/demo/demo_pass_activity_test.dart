// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a pass of the Demo pays for, as the server decides it: a pass sold for some categories covers the classes of
// those alone, a pass that names none covers every class. The price on a class card, the place booked and the desk's
// settling all give the same answer, and a pass that does not cover a class keeps its classes.
import 'package:deskilo/core/demo/data/demo_money.dart' show demoStudioPilatesMatId, demoStudioYogaFlowId;
import 'package:deskilo/core/demo/data/workspace_repository.dart' show FakeWorkspaceMembership;
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart' show demoStudioSpaceId;
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart' show demoStudioHeldBy;
import 'package:deskilo/core/demo/seed/demo_studio_history_money.dart' show demoStudioHistoryOf;
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/domain/session_products.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The two categories the classes of the studio are put in here, and a pass sold for each of them, for both and for all.
const _flow = 'cat-flow', _mat = 'cat-mat';

/// The studio opened by who owns it, its two classes in a category each.
///
/// The person is a customer of it who holds nothing yet: the price of a class is asked as [customer] reads it, the rest is
/// done by the desk, with [read].
Future<({ProviderContainer read, ProviderContainer customer, String me})> _studio() async {
  final fixture = DemoFixture.build()..revealStudio();
  final services = fixture.space(DemoSpaceKey.studio).money.services;
  for (final (i, s) in services.indexed) {
    if (s.id == demoStudioYogaFlowId) services[i] = s.copyWith(categoryId: _flow);
    if (s.id == demoStudioPilatesMatId) services[i] = s.copyWith(categoryId: _mat);
  }
  final studio = fixture.workspaces.workspaces.firstWhere((w) => w.id == demoStudioSpaceId);
  final history = demoStudioHistoryOf(fixture.space(DemoSpaceKey.studio).money)!;
  final id = history.customers
      .firstWhere((c) => c.left == null && demoStudioHeldBy(history, c.id).isEmpty &&
          !history.coming.any((b) => b.customerId == c.id))
      .id;
  /// The studio as [who] reads it; its owner without one.
  Future<ProviderContainer> opened([Member? who]) async {
    final container = ProviderContainer(overrides: [
      ...demoOverrides(fixture),
      currentWorkspaceProvider.overrideWith((ref) async => studio),
      if (who != null) myMemberProvider.overrideWith((_) async => who),
    ]);
    addTearDown(container.dispose);
    addTearDown(container.listen(myMemberProvider, (_, _) {}).close);
    await container.read(currentWorkspaceProvider.future);
    await container.read(enabledFeaturesProvider.future);
    await container.read(myMemberProvider.future);
    return container;
  }
  final owner = await opened();
  final me = fixture.space(DemoSpaceKey.studio).workspaces.memberOf(id)!;
  return (read: owner, customer: await opened(me), me: id);
}

/// Gives [memberId] a pass of ten classes for the categories [limits].
Future<void> _grant(ProviderContainer read, String memberId, Set<String> limits) async {
  final name = 'Ten of ${limits.join(' and ')}';
  final product = await read.read(sessionProductRepositoryProvider).saveProduct(
    demoStudioSpaceId,
    SessionProductDraft(
      kind: SessionProductKind.sessionPass, name: name, sessions: 10, validityDays: 90, categoryIds: limits,
      priceMinor: 9000, currency: 'GBP',
    ),
  );
  await read.read(deskTasksPortProvider).grant(demoStudioSpaceId, requestId: name, holderId: memberId,
      productId: product.id, reason: 'A gift');
}

void main() {
  for (final (limits, flow, mat) in [
    (const {_flow}, true, false),
    (const {_mat}, false, true),
    (const {_flow, _mat}, true, true),
    (const <String>{}, true, true),
    (const {'cat-nobody-gives'}, false, false),
  ]) {
    test('a pass for ${limits.isEmpty ? 'everything' : limits.join(' and ')} pays for those classes alone', () async {
      final (:read, :customer, :me) = await _studio();
      await _grant(read, me, limits);
      final now = read.read(clockProvider).now();
      final until = now.add(const Duration(days: 14));
      final book = read.read(sessionBookingPortProvider);
      final classes = await book.upcoming(demoStudioSpaceId, from: now, to: until);
      final prices = await customer.read(classPricePortProvider).prices(demoStudioSpaceId, from: now, to: until);
      var left = 10;
      for (final (service, pays) in [(demoStudioYogaFlowId, flow), (demoStudioPilatesMatId, mat)]) {
        final s = classes.firstWhere((s) => s.serviceId == service && s.placesLeft > 0);
        expect(prices[s.id]!.covered, pays, reason: 'the card of ${s.serviceName}');
        await book.book(demoStudioSpaceId, requestId: s.id, sessionId: s.id, memberId: me);
        final places = (await read.read(sessionRosterPortProvider).roster(demoStudioSpaceId, s.id)).places;
        final mine = places.singleWhere((p) => p.memberId == me).payment!;
        expect((mine.paidBy != null, mine.openMinor == null, mine.passHeld), (pays, pays, false),
            reason: 'the place in ${s.serviceName}');
        if (pays) left--;
        final held = (await read.read(sessionHoldingsPortProvider).holdingsOf(demoStudioSpaceId, me)).entitlements;
        expect(held.single.sessionsLeft, left, reason: 'the pass after ${s.serviceName}');
      }
    });
  }
}
