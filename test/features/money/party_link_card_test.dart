// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3: on a teacher's or a supplier's record, the business it is. The host types the code the business gave
// it and asks: the link waits for an answer and the business asked is told. A code that cannot be one is refused
// before anything is sent. Once the business confirms, the card names it; ending asks first, then the record offers
// the code again. The business asked reads who asks for whom, and confirms.
import 'package:deskilo/core/demo/data/fake_billing_party_links.dart';
import 'package:deskilo/core/demo/data/fake_party_links.dart';
import 'package:deskilo/features/money/domain/party_link.dart';
import 'package:deskilo/features/money/presentation/widgets/asked_party_links.dart';
import 'package:deskilo/features/money/presentation/widgets/party_link_card.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 12, 7);

({FakePartyLinkRepository links, List<String> told}) _repos() {
  final codes = FakeBillingPartyLinkRepository(businesses: const {'ws-ines': 'Inès Yoga'}, clock: () => _today);
  final told = <String>[];
  final links = FakePartyLinkRepository(
    businesses: const {'ws-1': 'Studio Soleil', 'ws-ines': 'Inès Yoga'},
    useCode: codes.useCode,
    clock: () => _today,
    onRequested: (target, id) => told.add('$target:$id'),
  )..subjectNames['p-ines'] = 'Inès Morel';
  _codes = codes;
  return (links: links, told: told);
}

late FakeBillingPartyLinkRepository _codes;

Future<void> _pump(WidgetTester tester, FakePartyLinkRepository links, Widget child) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [partyLinkRepositoryProvider.overrideWithValue(links)],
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

const _card = PartyLinkCard(workspaceId: 'ws-1', kind: PartyLinkKind.teacher, subjectId: 'p-ines', subjectName: 'Inès Morel');

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _open(WidgetTester tester) async {
  await tester.tap(_key('party-link-open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('the host asks with the code; the link waits and the business is told', (tester) async {
    final r = _repos();
    final made = await _codes.makeCode('ws-ines', 'req-code');
    await _pump(tester, r.links, _card);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.billingCustomerLinkNone), findsOneWidget, reason: 'the record says it in one line');
    await _open(tester);
    expect(find.text(l10n.partyLinkIntroTeacher), findsOneWidget, reason: 'the task explains it');

    await tester.enterText(_key('party-link-code'), made.text!.toLowerCase());
    await tester.tap(_key('party-link-ask'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    expect(tester.widget<Text>(_key('party-link-state')).data, startsWith(l10n.businessLinkStateRequested),
        reason: 'the record says the link waits');
    expect(r.told, ['ws-ines:party-link-1']);
  });

  testWidgets('a code that cannot be one is refused before anything is sent', (tester) async {
    final r = _repos();
    await _pump(tester, r.links, _card);
    await _open(tester);
    await tester.enterText(_key('party-link-code'), 'not a code');
    await tester.tap(_key('party-link-ask'));
    await tester.pump();

    expect(_key('party-link-problem'), findsOneWidget);
    expect(r.links.calls, isEmpty);
  });

  testWidgets('confirmed, the card names the business; ended after the question, the code is offered again',
      (tester) async {
    final r = _repos();
    final made = await _codes.makeCode('ws-ines', 'req-code');
    final link = await r.links.request('ws-1', PartyLinkKind.teacher, 'p-ines', made.text!, 'req-1');
    await r.links.decide(link.id, accept: true);
    await _pump(tester, r.links, _card);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(tester.widget<Text>(_key('party-link-state')).data, startsWith('Linked with Inès Yoga since '));

    await _open(tester);
    await tester.tap(_key('party-link-end'));
    await tester.pump();
    expect(find.text(l10n.partyLinkEndAsk('Inès Morel')), findsOneWidget);
    await tester.tap(_key('party-link-end-confirm'));
    await tester.pump();
    await tester.pump();

    expect(r.links.calls.last, 'revoke');
    expect(_key('party-link-code'), findsOneWidget);
  });

  testWidgets('the business asked reads who asks for whom and confirms', (tester) async {
    final r = _repos();
    final made = await _codes.makeCode('ws-ines', 'req-code');
    final link = await r.links.request('ws-1', PartyLinkKind.teacher, 'p-ines', made.text!, 'req-1');
    await _pump(tester, r.links, const AskedPartyLinks(workspaceId: 'ws-ines'));
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(find.text(l10n.partyLinkAskedTeacher('Studio Soleil', 'Inès Morel')), findsOneWidget);

    await tester.tap(_key('party-link-confirm-${link.id}'));
    await tester.pump();
    await tester.pump();

    expect(r.links.calls.last, 'decide');
    expect(_key('party-link-asked-end-${link.id}'), findsOneWidget);
  });
}
