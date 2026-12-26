// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The switch at a link keeps its state in the Demo: the list of the own links says since when and by whom, the other
// business reads nothing of it, and it ends with the link.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/billing_party_link.dart' show BillingPartyLink;
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;

const _atelier = demoFirstSpaceId, _kessler = demoFreelancerSpaceId;

void main() {
  testWidgets('what the Atelier sets at its supplier stands in its own list, and goes off again', (tester) async {
    await pumpDemo(tester, openHub: false);
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await tester.runAsync(() async {
      /// The Atelier's link to Kessler Conseil, as its list says it now.
      Future<PartyLink> own() async =>
          (await container.read(partyLinkRepositoryProvider).linksOf(_atelier, PartyLinkKind.supplier)).firstWhere(
            (l) => l.targetWorkspaceId == _kessler,
          );
      final commands = container.read(counterpartCommandProvider);
      final link = await own();
      expect(link.autoAccept, isNull);
      expect(await commands.setAutoAccept(_atelier, link.id, on: true), isA<CommandDone<LinkAutoAccept?>>());
      expect((await own()).autoAccept?.by, isNotEmpty);
      final theirs = await container.read(billingPartyLinkRepositoryProvider).linksOf(_kessler);
      expect([for (final l in theirs) l.autoAccept], everyElement(isNull));
      expect(await commands.setAutoAccept(_atelier, link.id, on: false), isA<CommandDone<LinkAutoAccept?>>());
      expect((await own()).autoAccept, isNull);
    });
  });

  testWidgets('at a customer it stands the same way, and an ended link takes nothing on', (tester) async {
    await pumpDemo(tester, openHub: false);
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await tester.runAsync(() async {
      final links = container.read(billingPartyLinkRepositoryProvider);

      /// Kessler Conseil's link to the Atelier, as its list says it now.
      Future<BillingPartyLink> own() async =>
          (await links.linksOf(_kessler)).firstWhere((l) => l.targetWorkspaceId == _atelier);
      final commands = container.read(counterpartCommandProvider);
      final link = await own();
      expect(await commands.setAutoAccept(_kessler, link.id, on: true), isA<CommandDone<LinkAutoAccept?>>());
      expect((await own()).autoAccept, isNotNull);
      await links.revoke(link.id);
      expect((await own()).autoAccept, isNull);
      expect(await commands.setAutoAccept(_kessler, link.id, on: true), isA<CommandRefused<LinkAutoAccept?>>());
    });
  });
}
