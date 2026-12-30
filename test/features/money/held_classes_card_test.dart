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
/// from [from] on, whether an engagement of hers runs through a supplier, and whether that supplier is linked with her
/// business ([supplierLinked]).
Future<FakePartyLinkRepository> _links({
  required bool shared,
  DateTime? from,
  bool engaged = true,
  bool supplierLinked = true,
  DateTime? now,
}) async {
  final codes = FakeBillingPartyLinkRepository(businesses: const {'ws-ines': 'Inès Yoga'}, clock: () => _now);
  final links = FakePartyLinkRepository(
    businesses: const {'ws-1': 'Studio Soleil', 'ws-ines': 'Inès Yoga'},
    useCode: codes.useCode,
    clock: () => now ?? _now,
  )
    ..subjectNames['p-ines'] = 'Inès Morel'
    ..subjectNames['s-ines'] = 'Inès Yoga'
    // two engagements at the studio: the hours of the 5th are held for somebody else
    ..classesOf = ((id) => [
      (supplierId: 's-ines', held: _class(3, 60)),
      (supplierId: 's-other', held: _class(5, 90)),
      (supplierId: 's-ines', held: _class(10, 45)),
    ])
    ..engagementsOf = ((_, _) => [
      if (engaged) (supplierId: 's-ines', from: DateTime(2026, 9), until: null),
      if (engaged) (supplierId: 's-other', from: DateTime(2026, 9), until: null),
    ]);
  final made = await codes.makeCode('ws-ines', 'req-code');
  final link = await links.request('ws-1', PartyLinkKind.teacher, 'p-ines', made.text!, 'req-1');
  await links.decide(link.id, accept: true);
  if (supplierLinked) {
    final code = await codes.makeCode('ws-ines', 'req-supplier-code');
    final supplier = await links.request('ws-1', PartyLinkKind.supplier, 's-ines', code.text!, 'req-2');
    await links.decide(supplier.id, accept: true);
  }
  if (shared) await links.shareHours(link.id, share: true, from: from);
  return links;
}

Future<void> _pump(WidgetTester tester, FakePartyLinkRepository links, Widget child) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        partyLinkRepositoryProvider.overrideWithValue(links),
        clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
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

const _card = PartyLinkCard(workspaceId: 'ws-1', kind: PartyLinkKind.teacher, subjectId: 'p-ines', subjectName: 'Inès Morel');

/// Opens the link task from the card.
Future<void> _open(WidgetTester tester) async {
  await tester.tap(_key('party-link-open'));
  await tester.pumpAndSettle();
}

/// Enters [day] as the first shared day and saves it.
Future<void> _enterDay(WidgetTester tester, String day) async {
  await tester.enterText(find.descendant(of: _key('party-link-hours-day'), matching: find.byType(EditableText)), day);
  await tester.pump();
  await tester.tap(_key('party-link-hours-day-save'));
  await tester.pumpAndSettle();
}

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
    final links = await _links(shared: true, from: DateTime(2026, 9));
    await _pump(tester, links, const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));

    expect(find.text('Inès Morel'), findsOneWidget);
    expect(find.textContaining('Yoga'), findsNWidgets(2));
    expect(find.text(l10n.heldClassesTotal(1, 45)), findsOneWidget);

    await tester.tap(_key('held-classes-previous'));
    await tester.pump();
    await tester.pump();
    expect(_key('held-classes-none'), findsOneWidget, reason: 'October has no class');
  });

  testWidgets('switched on, the hours are shared from today; the day is set earlier and saved at once', (tester) async {
    final links = await _links(shared: false);
    await _pump(tester, links, _card);
    await _open(tester);
    await tester.tap(_key('party-link-share-hours'));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.partyLinkHoursSince('Nov 20, 2026')), findsOneWidget);

    await _enterDay(tester, '11/10/2026');

    expect(find.text(l10n.partyLinkHoursSince('Nov 10, 2026')), findsOneWidget);
    final read = await links.hoursOf('ws-ines', 'ws-1', DateTime(2026, 11), DateTime(2026, 11, 30));
    expect([for (final c in read.single.classes) c.day.day], [10], reason: 'the 3rd is before that day, the 5th is not hers');
  });

  testWidgets('a day the server refuses is said under the switch, and the day stays', (tester) async {
    // at the studio it is still the day before
    final links = await _links(shared: true, now: DateTime(2026, 11, 19, 12));
    await _pump(tester, links, _card);
    await _open(tester);
    await _enterDay(tester, '11/20/2026');

    expect(tester.widget<Text>(_key('party-link-hours-problem')).data, l10n.partyLinkHoursDayAhead);
    expect(find.text(l10n.partyLinkHoursSince('Nov 19, 2026')), findsOneWidget);
  });

  testWidgets('a day after today is said in the field and offers nothing to save', (tester) async {
    await _pump(tester, await _links(shared: true), _card);
    await _open(tester);
    await tester.enterText(find.descendant(of: _key('party-link-hours-day'), matching: find.byType(EditableText)), '11/21/2026');
    await tester.pump();
    expect(_key('party-link-hours-day-save'), findsNothing);
  });

  testWidgets('a link that ended meanwhile takes no other day', (tester) async {
    final links = await _links(shared: true);
    await _pump(tester, links, _card);
    await _open(tester);
    // the link is ended from the other side while the page is open
    await links.revoke((await links.linksOf('ws-1', PartyLinkKind.teacher)).single.id);
    await _enterDay(tester, '11/10/2026');

    expect(links.calls.last, 'shareHours');
    expect((await links.linksOf('ws-1', PartyLinkKind.teacher)).single.hoursShared, isFalse);
    expect(_key('party-link-hours-day'), findsNothing, reason: 'the link that ended is not offered any more');
  });

  testWidgets('without an engagement the link says so and leads back to the engagements', (tester) async {
    await _pump(tester, await _links(shared: true, engaged: false), _card);
    expect(find.text(l10n.partyLinkHoursNoEngagement('Inès Yoga')), findsOneWidget, reason: 'the record says it');
    await _open(tester);
    await tester.tap(_key('party-link-hours-way'));
    await tester.pumpAndSettle();
    expect(_key('party-link-task'), findsNothing, reason: 'the record with the engagements is under the task');
  });

  testWidgets('with an engagement whose supplier is not linked, the link says which step is left', (tester) async {
    await _pump(tester, await _links(shared: true, supplierLinked: false), _card);
    expect(find.text(l10n.partyLinkHoursNoSupplierLink('Inès Yoga')), findsOneWidget);
    expect(find.text(l10n.partyLinkHoursNoEngagement('Inès Yoga')), findsNothing);
  });

  testWidgets('a test business with a chosen date shares nothing with a real one, and both are told why', (tester) async {
    final links = await _links(shared: true)
      ..datedBesideReal = (host, target) => host == 'ws-1' && target == 'ws-ines';
    await _pump(tester, links, _card);
    expect(find.text(l10n.partyLinkHoursChosenDate('Inès Yoga')), findsOneWidget);
    expect(_key('party-link-hours-way'), findsNothing, reason: 'there is nothing to add');
    await _pump(tester, links, const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));
    expect(find.text(l10n.heldClassesChosenDate('Inès Morel')), findsOneWidget);
    expect(find.text(l10n.heldClassesNoEngagement('Inès Morel')), findsNothing);
  });

  testWidgets('the business is told that the customer has no engagement through it', (tester) async {
    await _pump(tester, await _links(shared: true, engaged: false), const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));
    expect(_key('held-classes-none'), findsOneWidget);
    expect(find.text(l10n.heldClassesNoEngagement('Inès Morel')), findsOneWidget);
    expect(_key('held-classes-total'), findsNothing);
  });

  testWidgets('a month that began before the hours were shared says from which day they are', (tester) async {
    await _pump(tester, await _links(shared: true, from: DateTime(2026, 11, 9)), const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));
    expect(find.text(l10n.partyLinkHoursSince('Nov 9, 2026')), findsOneWidget);
    expect(find.text(l10n.heldClassesTotal(0, 45)), findsOneWidget);
  });

  testWidgets('a host that shares nothing shows nothing on the customer''s record', (tester) async {
    await _pump(tester, await _links(shared: false), const HeldClassesCard(workspaceId: 'ws-ines', hostWorkspaceId: 'ws-1'));

    expect(_key('held-classes-ws-1'), findsNothing);
    expect(_key('held-classes-retry'), findsNothing);
  });
}
