// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What was given to a person on their own calendar: the work of a project they were named in, with its place, and the
// invoices they look after, with whose they are and what is still to pay. Read as the server writes it, shown at the width
// of a phone in German at twice the text size, and the same in the Demo.
import 'dart:convert';

import 'package:deskilo/app/me_dates_wiring.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/data/supabase_me_calendar_repository.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/presentation/me_calendar_style.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/projects/domain/member_time.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show InvoiceMatch;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

final _now = DateTime(2026, 5, 13, 8);

/// The due day of an invoice of Rose Martin, called by its [title], as the server answers it.
MeCalendarItem _due(String title, String state, int? amount, int hour) => MeCalendarItem(
  kind: MeCalendarKind.invoiceDue,
  id: 'i-$title',
  businessId: 'ws-1',
  business: 'Atelier',
  member: true,
  at: DateTime(2026, 5, 13, hour),
  title: title,
  state: state,
  amountMinor: amount,
  currency: 'EUR',
  number: 'A-1',
  invoiceId: 'i-$title',
  billedAs: 'Rose Martin',
  key: 'invoice_due:i-$title',
);

/// An event the person was given on a project.
final _visit = MeCalendarItem(
  kind: MeCalendarKind.project,
  id: 'p-1',
  businessId: 'ws-1',
  business: 'Atelier',
  member: true,
  at: DateTime(2026, 5, 13, 9),
  until: DateTime(2026, 5, 13, 10),
  title: 'Site visit',
  state: 'entry',
  place: '3 rue du Port',
  own: true,
  key: 'project:e-1',
);

class _Fixed implements MeCalendarRepository {
  const _Fixed(this.items);

  final List<MeCalendarItem> items;

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      MeCalendarPage(items);
}

void main() {
  test('the server\'s answer is read as written, and one of before keeps its words', () async {
    Map<String, Object?> row(String key, Map<String, Object?> more) => {
      'kind': 'invoice_due', 'id': 'i-1', 'business_id': 'ws-1', 'business': 'Atelier', 'member': true, 'at': '2026-05-12T22:00:00Z',
      'title': 'Rent', 'state': 'due', 'number': 'A-1', 'currency': 'EUR', 'key': key, 'day': '2026-05-13', 'all_day': false, ...more,
    };
    final client = SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient(
        (request) async => Response(
          jsonEncode({
            'items': [
              row('a', {'amount_minor': 4000, 'invoice_id': 'i-1', 'billed_as': 'Rose Martin'}),
              row('b', {'state': 'waiting', 'amount_minor': null, 'invoice_id': 'i-1'}),
              row('c', {'state': 'paid', 'amount_minor': null, 'invoice_id': 'i-1'}),
              row('d', {'amount_minor': 10000}),
              row('e', {'kind': 'reminder', 'id': 'r-1', 'invoice_id': 'i-1'}),
              row('f', {'kind': 'project', 'id': 'p-1', 'state': 'entry', 'place': '3 rue du Port', 'own': true}),
            ],
            'next': null,
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: request,
        ),
      ),
    );
    addTearDown(client.dispose);
    final items = (await SupabaseMeCalendarRepository(client).page(DateTime(2026, 5, 11), DateTime(2026, 5, 18))).items;
    final l10n = lookupAppLocalizations(const Locale('en'));
    final said = [for (final i in items) meCalendarDocumentText(l10n, AppFormat.fallback, i)];
    expect(said[0], allOf(contains('A-1'), contains('40.00'), contains('still to pay')));
    expect(said[1], 'A-1 · the payment waits for approval');
    expect(said[2], 'A-1 · nothing left to pay');
    expect(said[3], allOf(contains('100.00'), isNot(contains('still to pay'))), reason: 'a server of before names the whole amount');
    expect([for (final i in items) i.standing.name], ['settled', 'open', 'settled', 'settled', 'settled', 'settled']);
    expect(items[0].billedAs, 'Rose Martin');
    expect([items[3].opensInvoice, items[4].opensInvoice, items[5].opensInvoice], ['i-1', 'i-1', null]);
    expect((items[5].place, items[5].own, items[0].own), ('3 rue du Port', true, false));
  });

  testWidgets('on a phone in German at twice the text size each date says what it asks for, and opens', (tester) async {
    final opened = <String?>[];
    await pumpApp(
      tester,
      null,
      locale: const Locale('de'),
      textScale: 2,
      size: const Size(390, 3000),
      router: GoRouter(
        initialLocation: '/me/calendar',
        routes: [
          GoRoute(
            path: '/me/calendar',
            builder: (_, _) => MeCalendarScreen(
              openBusiness: (_, _, _) async {},
              openRecord: (_, _, item) async => opened.add(item.own ? 'own ${item.id}' : item.opensInvoice),
            ),
          ),
        ],
      ),
      overrides: [
        clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
        meCalendarRepositoryProvider.overrideWithValue(
          _Fixed([_visit, _due('Miete', 'due', 4000, 11), _due('Strom', 'waiting', null, 12), _due('Wasser', 'paid', null, 13)]),
        ),
      ],
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(boardEntryWords(tester, 'Site visit'), contains('3 rue du Port, Atelier'));
    expect(boardEntryWords(tester, 'Miete'), allOf(contains('Rose Martin'), contains('noch'), contains('zu zahlen')));
    expect(boardEntryWords(tester, 'Strom'), contains('die Zahlung wartet auf Freigabe'));
    expect(boardEntryWords(tester, 'Wasser'), contains('nichts mehr zu zahlen'));
    for (final (title, facts) in [
      ('Miete', ['me-calendar-peek-billed-as', 'me-calendar-peek-document']),
      ('Site visit', ['me-calendar-peek-at']),
    ]) {
      await tester.ensureVisible(boardEntry(title).first);
      await tester.tap(boardEntry(title).first);
      await tester.pumpAndSettle();
      for (final fact in facts) {
        expect(find.byKey(ValueKey(fact)), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const ValueKey('me-calendar-peek-open')));
      await tester.pumpAndSettle();
    }
    expect(opened, ['i-Miete', 'own p-1']);
  });

  test('a member\'s own work: what they were given and recorded, not a time refused', () {
    MemberTime time(String id, MemberTimeState state) =>
        MemberTime(id: id, project: 'p-1', day: '2026-05-13', label: id, minutes: 60, state: state);
    final book = MemberTimeBook(
      times: [time('Walls', MemberTimeState.posted), time('Roof', MemberTimeState.awaiting), time('Refused', MemberTimeState.returned)],
      tasks: [
        MemberTask(id: 'v', project: 'p-1', day: '2026-05-13', label: 'Visit', minutes: 90, atTime: DateTime(2026, 5, 13, 9), place: 'Port'),
        const MemberTask(id: 'l', project: 'p-1', day: '2026-06-30', label: 'Later', minutes: 60),
      ],
    );
    final items = meOwnWorkItems(book, 'ws-1', 'Atelier', DateTime(2026, 5, 11), DateTime(2026, 5, 18));
    expect(
      [for (final i in items) '${i.key} ${i.place ?? '-'} ${i.allDay} ${i.own}'],
      ['project:v Port false true', 'project:Walls - true true', 'project:Roof - true true'],
    );
    expect(items.first.until, DateTime(2026, 5, 13, 10, 30));
  });

  /// The calendar of [persona] in the Demo two months around its day, over [fixture].
  Future<List<MeCalendarItem>> demoCalendar(DemoPersona persona, DemoFixture fixture) async {
    final container = ProviderContainer(overrides: demoOverrides(fixture..becomePersona(persona)));
    addTearDown(container.dispose);
    // the Demo asks the rights of the house that is open, as the app has read them
    container
      ..listen(myPermissionsProvider, (_, _) {})
      ..listen(enabledFeaturesSyncProvider, (_, _) {})
      ..listen(myMemberProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    await container.read(myMemberProvider.future);
    await Future<void>.delayed(Duration.zero);
    return readMeCalendar(
      container.read(meCalendarRepositoryProvider),
      demoSeedNow.subtract(const Duration(days: 60)),
      demoSeedNow.add(const Duration(days: 60)),
    );
  }

  test('in the Demo the due day of an invoice says whose it is and what is still to pay', () async {
    final fixture = DemoFixture.build(), money = fixture.spaceMoney.at(DemoSpaceKey.of(demoFreelancerSpaceId));
    // KC-2026-0005 has a day to pay by and is not paid; two others get one here, and one of these is paid in part
    for (final (n, i) in [...money.invoices].indexed) {
      if (const {'KC-2026-0002', 'KC-2026-0003'}.contains(i.number)) money.invoices[n] = i.copyWith(dueOn: demoSeedNow);
      if (i.number != 'KC-2026-0002') continue;
      money.invoiceMatchesStore[i.id] = InvoiceMatch(invoiceId: i.id, paidCents: 2000, resolution: 'under_accepted', matchedAt: demoSeedNow);
    }
    Future<List<String>> due(DemoPersona persona) async => [
      for (final i in await demoCalendar(persona, fixture))
        if (i.kind == MeCalendarKind.invoiceDue) '${i.number} ${i.dueStands?.name} ${i.amountMinor} ${i.billedAs}',
    ];
    expect(await due(DemoPersona.owner), [
      allOf(startsWith('KC-2026-0003 settled null '), isNot(endsWith('null'))),
      allOf(startsWith('KC-2026-0005 toPay 1500 '), isNot(endsWith('null'))),
    ]);
    expect(await due(DemoPersona.admin), [allOf(startsWith('KC-2026-0002 toPay 4000 '), isNot(endsWith('null')))]);
  });

  test('in the Demo Bruno finds the work he was given, once, and it leads to his page Time', () async {
    final items = await demoCalendar(DemoPersona.member, DemoFixture.build());
    final own = [for (final i in items) if (i.own) i];
    expect(own, isNotEmpty);
    expect({for (final i in own) i.businessId}, {DemoSpaceKey.home.id});
    expect({for (final i in items) i.key}.length, items.length);
    final ada = await demoCalendar(DemoPersona.owner, DemoFixture.build());
    expect(ada.where((i) => i.own), isEmpty, reason: 'she reads the whole book there');
  });
}
