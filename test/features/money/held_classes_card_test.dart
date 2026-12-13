// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 4: the host shares a linked teacher's classes held with the teacher's business, by a switch on the link;
// that business reads them beside the host as its customer, a month at a time, with the hours in all. A host that
// shares nothing shows nothing on the customer's record.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/presentation/widgets/held_classes_card.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 11, 20, 12);

HeldClass _class(int day, int minutes) => (
  day: DateTime(2026, 11, day),
  startsAt: DateTime(2026, 11, day, 9, 30),
  endsAt: DateTime(2026, 11, day, 9, 30).add(Duration(minutes: minutes)),
  minutes: minutes,
  service: 'Yoga',
);

/// The studio (ws-1) and Inès's business (ws-ines), her link confirmed; [shared] whether the studio shares her hours.
Future<FakePartyLinkRepository> _links({required bool shared}) async {
  final codes = FakeBillingPartyLinkRepository(businesses: const {'ws-ines': 'Inès Yoga'}, clock: () => _now);
  final links = FakePartyLinkRepository(
    businesses: const {'ws-1': 'Studio Soleil', 'ws-ines': 'Inès Yoga'},
    useCode: codes.useCode,
    clock: () => _now,
  )
    ..subjectNames['p-ines'] = 'Inès Morel'
    ..classesOf = ((id) => [_class(3, 60), _class(10, 45)]);
  final made = await codes.makeCode('ws-ines', 'req-code');
  final link = await links.request('ws-1', PartyLinkKind.teacher, 'p-ines', made.text!, 'req-1');
  await links.decide(link.id, accept: true);
  if (shared) await links.shareHours(link.id, share: true);
  return links;
}

Future<void> _pump(WidgetTester tester, FakePartyLinkRepository links, Widget child) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        partyLinkRepositoryProvider.overrideWithValue(links),
        clockProvider.overrideWithValue(FixedClock(_now)),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// The switch inside the kit's committing row.
final _shareSwitch = find.descendant(of: _key('party-link-share-hours'), matching: find.byType(SwitchListTile));

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  testWidgets('the host shares a confirmed teacher link''s hours with a switch', (tester) async {
    final links = await _links(shared: false);
    await _pump(
      tester,
      links,
      const PartyLinkCard(workspaceId: 'ws-1', kind: PartyLinkKind.teacher, subjectId: 'p-ines', subjectName: 'Inès Morel'),
    );
    await tester.tap(_key('party-link-open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text(l10n.partyLinkShareHours('Inès Yoga')), findsOneWidget);
    expect(tester.widget<SwitchListTile>(_shareSwitch).value, isFalse);

    await tester.tap(_key('party-link-share-hours'));
    await tester.pump();
    await tester.pump();

    expect(links.calls.last, 'shareHours');
    expect(tester.widget<SwitchListTile>(_shareSwitch).value, isTrue);
  });

  testWidgets('the teacher''s business reads the classes held beside its customer, with the hours in all',
      (tester) async {
    await _pump(tester, await _links(shared: true), const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));

    expect(find.text('Inès Morel'), findsOneWidget);
    expect(find.textContaining('Yoga'), findsNWidgets(2));
    expect(find.text(l10n.heldClassesTotal(1, 45)), findsOneWidget);

    await tester.tap(_key('held-classes-previous'));
    await tester.pump();
    await tester.pump();
    expect(_key('held-classes-none'), findsOneWidget, reason: 'October has no class');
  });

  testWidgets('a host that shares nothing shows nothing on the customer''s record', (tester) async {
    await _pump(tester, await _links(shared: false), const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));

    expect(_key('held-classes-ws-1'), findsNothing);
    expect(_key('held-classes-retry'), findsNothing);
  });
}
