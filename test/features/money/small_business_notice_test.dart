// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The notice about the limit for small businesses as a person reads it: on Invoicing and on the till's day close, on a phone and
// at a desk, with a server that counts the till, one that does not yet, and one that does not answer.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/money/demo_small_business_turnover.dart';
import 'package:deskilo/features/money/data/supabase_small_business_turnover.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_day_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/small_business_notice.dart';
import 'package:deskilo/features/money/providers/small_business_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/read_probe.dart';

/// A server whose answer for this year is [running]; it keeps what was confirmed.
class _Server implements SmallBusinessTurnoverReader {
  _Server({this.running, this.before});

  /// This year's limits; null for a server that has no such answer.
  List<SmallBusinessLimit>? running;
  List<SmallBusinessLimit>? before;
  Exception? failure;

  /// Which day counts, what is open and what is paid without a day, all of this year.
  CountedOn countedOn = CountedOn.issued;
  (int, int) unpaid = (0, 0);
  List<NotCountedDocument> undated = const [];

  /// Whether the rule of the day is confirmed, and what falls between two rules in each year.
  bool confirmed = true;
  Map<int, List<NotCountedDocument>> between = const {};
  bool refuses = false;
  final told = <String>{};

  @override
  Future<SmallBusinessTurnover?> read(SmallBusinessAsk ask) async {
    if (failure case final f?) throw f;
    final limits = ask.year == kTestNow.year ? running : before;
    if (running == null) return null;
    return SmallBusinessTurnover(
      year: ask.year,
      turnoverMinor: 2600000,
      countedOn: countedOn,
      unpaidMinor: ask.year == kTestNow.year ? unpaid.$1 : 0,
      unpaidCount: ask.year == kTestNow.year ? unpaid.$2 : 0,
      undated: ask.year == kTestNow.year ? undated : const [],
      countedOnConfirmed: confirmed,
      betweenRules: between[ask.year] ?? const [],
      notCounted: ask.year == kTestNow.year ? const [(number: 'R-9', currency: 'USD', amountMinor: 12000)] : const [],
      limits: [
        for (final l in limits ?? const <SmallBusinessLimit>[])
          _limit(l.limitMinor, passedOn: l.passedOn, invoices: l.passedOnInvoices, told: told.contains(l.key), measured: l.measuredMinor),
      ],
    );
  }

  @override
  Future<void> tellTill(SmallBusinessAsk ask, String limitKey) async {
    if (refuses) throw Exception('refused');
    told.add(limitKey);
  }
}

SmallBusinessLimit _limit(int minor, {DateTime? passedOn, DateTime? invoices, bool told = false, int measured = 2600000}) => SmallBusinessLimit(
  key: 'k$minor',
  effect: minor == 10000000 ? ThresholdEffect.immediate : ThresholdEffect.nextYear,
  servicesOnly: false,
  limitMinor: minor,
  measuredMinor: measured,
  tillMinor: 1600000,
  passedOn: passedOn,
  passedOnInvoices: invoices,
  tillTold: told,
);

/// The limit of 25 000 passed on 5 August, by the till alone.
final _byTill = _limit(2500000, passedOn: DateTime(kTestNow.year, 8, 5));

FakeWorkspaceRepository _workspace({String regime = 'exempt'}) {
  final repo = FakeWorkspaceRepository.withWorkspace();
  repo.workspaces[0] = repo.workspaces[0].copyWith(vatRegime: regime);
  return repo;
}

/// An invoice of this March over [net], without VAT.
Invoice _invoice(int net) => Invoice(
  id: 'inv', workspaceId: 'ws-1', memberId: 'member-1', number: 'inv', issuedAt: DateTime(kTestNow.year, 3, 4),
  period: '2026-03', title: 'inv', lines: const [], totalCents: net, currency: 'EUR', memberName: 'Kunde', memberAddress: '',
  workspaceName: 'Demo', workspaceAddress: '', issuerName: '', signature: '',
  vatTotals: [InvoiceVatTotal(percent: 0, category: 'E', grossCents: net, netCents: net, vatCents: 0)],
);

const _key = ValueKey('small-business-notice');
const _news = ValueKey('small-business-till-news');
const _read = ValueKey('small-business-till-news-read');

void main() {
  /// Pumps [page] of a German business that charges no VAT.
  Future<void> pump(
    WidgetTester tester, {
    SmallBusinessTurnoverReader? reader,
    Widget page = const Scaffold(body: SingleChildScrollView(child: OpenBusinessSmallBusinessNotice())),
    double width = 390,
    String regime = 'exempt',
    DemoMoney? money,
    List<Override> more = const [],
  }) async {
    await pumpStateScreen(
      tester,
      page,
      size: Size(width, 844),
      overrides: [
        ...standardTestOverrides(money: money, workspace: _workspace(regime: regime), smallBusinessTurnover: reader),
        ...more,
      ],
    );
    await tester.pumpAndSettle();
  }

  for (final width in const [390.0, 1440.0]) {
    testWidgets('at $width: the turnover, the part of the till, the limit and the day', (tester) async {
      await pump(tester, reader: _Server(running: [_byTill]), width: width);
      final text = find.descendant(of: find.byKey(_key), matching: find.byType(Text));
      final said = tester.widgetList<Text>(text).map((t) => t.data).join(' ');
      for (final part in ['26,000.00', '16,000.00', '25,000.00', 'Aug 5', 'ends with this year']) {
        expect(said, contains(part));
      }
      expect(find.textContaining('R-9'), findsOneWidget, reason: 'the invoice in dollars is named');
      expect(tester.takeException(), isNull);
    });

    testWidgets('at $width: the day close shows it too, for a business that sells only at its till', (tester) async {
      await pump(
        tester,
        reader: _Server(running: [_byTill]),
        width: width,
        page: const TillDayScreen(workspaceId: 'ws-1', currency: 'EUR'),
      );
      expect(find.byKey(_key), findsOneWidget);
      expect(find.byKey(const ValueKey('day-close')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  const counted = ValueKey('small-business-counted-on');
  const unconfirmed = 'This rule has not been confirmed by a tax professional yet.';

  /// What the banner [key] says; empty without it.
  String said(WidgetTester tester, Key key) => tester
      .widgetList<Text>(find.descendant(of: find.byKey(key), matching: find.byType(Text)))
      .map((t) => t.data)
      .join(' ');

  testWidgets('beside the turnover: which day counts, and what is not yet paid', (tester) async {
    final server = _Server(running: [_byTill])
      ..countedOn = CountedOn.paid
      ..unpaid = (120000, 3);
    await pump(tester, reader: server);
    expect(said(tester, counted), 'An invoice counts here on the day it is paid. Not yet paid: €1,200.00 from 3 invoices. It counts when the money comes in.');
    await tester.pumpWidget(const SizedBox());
    await pump(tester, reader: server..unpaid = (-6000, 1));
    expect(said(tester, counted), contains('Still to be given back: €60.00.'));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, reader: server..countedOn = CountedOn.taxDue..unpaid = (50000, 1));
    expect(said(tester, counted), allOf(contains('Goods count on the day they are delivered.'), contains('€500.00 from 1 invoice.')));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, reader: _Server(running: [_byTill]));
    expect(said(tester, counted), 'An invoice counts here on the day it is issued.');
  });

  testWidgets('a limit that only the open invoices come near is not silent', (tester) async {
    final server = _Server(running: [_limit(2500000, measured: 1500000)])..countedOn = CountedOn.paid;
    await pump(tester, reader: server..unpaid = (400000, 2));
    expect(find.byKey(_key), findsNothing);
    expect(find.byKey(counted), findsNothing, reason: 'far from the limit with them too');
    await tester.pumpWidget(const SizedBox());
    await pump(tester, reader: server..unpaid = (600000, 2));
    expect(find.byKey(_key), findsNothing, reason: 'what is not paid is not turnover');
    expect(said(tester, counted), contains('€6,000.00'));
  });

  testWidgets('money without a day is named with its amount', (tester) async {
    await pump(tester, reader: _Server(running: [])..undated = const [(number: 'R-7', currency: 'EUR', amountMinor: 40000)]);
    expect(said(tester, const ValueKey('small-business-undated')),
        'Paid, but nobody recorded the day: R-7 (€400.00). These amounts are not in your turnover of ${kTestNow.year}.');
  });

  testWidgets('what falls between two rules is named without a limit that is near, in the year after too', (tester) async {
    const between = ValueKey('small-business-between-rules');
    const goods = (number: 'F-12', currency: 'EUR', amountMinor: 30000);
    const one = 'These amounts count in no year, because the rule changed between the two years: F-12 (€300.00). '
        'The goods were delivered, or the money came in, before the year of the invoice. Ask your accountant in which year they belong.';
    for (final year in [kTestNow.year, kTestNow.year - 1]) {
      await pump(tester, reader: _Server(running: [])..between = {year: const [goods]});
      expect(said(tester, between), one);
      expect(find.byKey(counted), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
    await pump(tester, reader: _Server(running: [])
      ..confirmed = false
      ..between = {kTestNow.year: const [goods, goods, goods, goods, goods]});
    expect(said(tester, between), allOf(contains('F-12 (€300.00) and 2 more, €1,500.00 together. The goods'), endsWith(unconfirmed)));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, reader: _Server(running: []));
    expect(find.byKey(between), findsNothing);
  });

  testWidgets('the day that counts says so where its rule is not confirmed', (tester) async {
    final server = _Server(running: [_byTill])..countedOn = CountedOn.taxDue;
    await pump(tester, reader: server..confirmed = false);
    expect(said(tester, counted), endsWith('Goods count on the day they are delivered. $unconfirmed'));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, reader: server..confirmed = true);
    expect(said(tester, counted), isNot(contains(unconfirmed)));
  });

  testWidgets('what the till changed is told until somebody has read it, then never again', (tester) async {
    final server = _Server(running: [_byTill]);
    await pump(tester, reader: server);
    expect(find.byKey(_news), findsOneWidget);
    await tester.tap(find.byKey(_read));
    await tester.pumpAndSettle();
    expect(server.told, {'k2500000'});
    expect(find.byKey(_news), findsNothing);
    expect(find.byKey(_key), findsOneWidget, reason: 'the standing notice stays');
  });

  testWidgets('a confirmation the server refuses leaves the sentence', (tester) async {
    await pump(tester, reader: _Server(running: [_byTill])..refuses = true);
    await tester.tap(find.byKey(_read));
    await tester.pumpAndSettle();
    expect(find.byKey(_news), findsOneWidget);
  });

  testWidgets('without the right to manage the billing it is read, not confirmed', (tester) async {
    await pump(
      tester,
      reader: _Server(running: [_byTill]),
      more: [myPermissionsProvider.overrideWithValue(const {WorkspacePermission.viewFinances})],
    );
    expect(find.byKey(_news), findsOneWidget);
    expect(find.byKey(_read), findsNothing);
  });

  testWidgets('without the right to see the finances nothing is asked or shown', (tester) async {
    await pump(
      tester,
      reader: _Server()..failure = const SocketException('asked'),
      more: [myPermissionsProvider.overrideWithValue(const {})],
    );
    expect(find.byType(Text), findsNothing);
  });

  testWidgets('a limit the invoices passed as well is no news of the till', (tester) async {
    final day = DateTime(kTestNow.year, 8, 5);
    await pump(tester, reader: _Server(running: [_limit(2500000, passedOn: day, invoices: day)]));
    expect(find.byKey(_key), findsOneWidget);
    expect(find.byKey(_news), findsNothing);
  });

  testWidgets('in the new year: the exemption ended with the year before', (tester) async {
    final day = DateTime(kTestNow.year - 1, 11, 3);
    await pump(tester, reader: _Server(running: const [], before: [_limit(2500000, passedOn: day, invoices: day)]));
    expect(find.textContaining('ended with that year'), findsOneWidget);
    expect(find.textContaining('${kTestNow.year - 1}'), findsOneWidget);
  });

  testWidgets('a failed read says the turnover is not known, and Try again reads it', (tester) async {
    final server = _Server(running: [_byTill])..failure = const SocketException('no route');
    await pump(tester, reader: server);
    expect(find.byKey(const ValueKey('small-business-unknown')), findsOneWidget);
    expect(find.byKey(_key), findsNothing);
    server.failure = null;
    await tester.tap(find.byKey(const ValueKey('small-business-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('small-business-unknown')), findsNothing);
    expect(find.byKey(_key), findsOneWidget);
  });

  testWidgets('a business that charges VAT is told nothing', (tester) async {
    await pump(tester, reader: _Server(running: [_byTill]), regime: 'vat_registered');
    expect(find.byKey(_key), findsNothing);
  });

  group('the server', () {
    /// A reader whose server answers each function with [answer].
    (SupabaseSmallBusinessTurnover, List<String>) serverOf(http.Response Function(http.Request) answer) {
      final asked = <String>[];
      final client = SupabaseClient(
        'https://server.test',
        'key',
        httpClient: MockClient((r) async {
          asked.add('${r.url.pathSegments.last} ${r.body}');
          return answer(r);
        }),
      );
      addTearDown(client.dispose);
      return (SupabaseSmallBusinessTurnover(client), asked);
    }

    const ask = (workspaceId: 'ws-1', country: 'DE', currency: 'EUR', year: 2026);

    test('answers the limits with their days', () async {
      final (reader, asked) = serverOf(
        (r) => http.Response(
          jsonEncode({
            'version': 1, 'year': 2026, 'currency': 'EUR', 'turnover_minor': 2600000, 'unsaid_minor': 100,
            'limits': [
              {
                'key': 'small_business_next_year', 'effect': 'next_year', 'measures': 'everything', 'for_goods': false,
                'limit_minor': 2500000, 'measured_minor': 2600000, 'till_minor': 1600000, 'passed_on': '2026-08-05',
                'passed_on_invoices': null, 'till_told': false, 'source': 's', 'confirmed': true,
              },
            ],
            'not_counted': [
              {'kind': 'invoice', 'number': 'R-9', 'day': '2026-04-01', 'currency': 'USD', 'amount_minor': 900, 'reason': 'currency'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: r,
        ),
      );
      final t = (await reader.read(ask))!;
      final limit = t.limits.single;
      expect((t.turnoverMinor, t.unsaidMinor, t.tillCounted), (2600000, 100, true));
      expect((limit.passedOn, limit.passedByTill, limit.servicesOnly), (DateTime(2026, 8, 5), true, false));
      expect(t.notCounted.single, (number: 'R-9', currency: 'USD', amountMinor: 900));
      expect((t.countedOn, t.unpaidMinor, t.unpaidCount, t.undated.length), (CountedOn.issued, 0, 0, 0), reason: 'a server that says none of it');
      expect((t.countedOnConfirmed, t.betweenRules.length), (true, 0), reason: 'nor this');
      await reader.tellTill(ask, limit.key);
      expect(asked.last, 'small_business_till_told_v1 {"p_workspace_id":"ws-1","p_year":2026,"p_limit_key":"small_business_next_year"}');
    });

    test('says which day counts, what is open and what is paid without a day', () async {
      final (reader, _) = serverOf(
        (r) => http.Response(
          jsonEncode({
            'version': 1, 'year': 2026, 'currency': 'EUR', 'turnover_minor': 100, 'unsaid_minor': 0, 'limits': <Object>[],
            'counts_on': 'paid', 'unpaid_minor': 500, 'unpaid_count': 2, 'counts_on_confirmed': false,
            'between_rules': [{'number': 'F-12', 'amount_minor': 300}, {'number': 'F-13', 'amount_minor': 200}], 'between_rules_minor': 500,
            'not_counted': [
              {'kind': 'invoice', 'number': 'R-7', 'day': '2026-04-01', 'currency': 'EUR', 'amount_minor': 400, 'reason': 'payment_day'},
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
          request: r,
        ),
      );
      final t = (await reader.read(ask))!;
      expect((t.countedOn, t.unpaidMinor, t.unpaidCount), (CountedOn.paid, 500, 2));
      expect(t.undated, [(number: 'R-7', currency: 'EUR', amountMinor: 400)]);
      expect(t.countedOnConfirmed, isFalse);
      expect(t.betweenRules.last, (number: 'F-13', currency: 'EUR', amountMinor: 200));
      expect(t.betweenRulesMinor, 500);
      expect(t.notCounted, isEmpty);
    });

    test('that names a day this release does not know keeps its turnover', () {
      expect([for (final w in ['', 'issued', 'paid', 'tax_due', 'new_word']) CountedOn.fromWire(w).name],
        ['issued', 'issued', 'paid', 'taxDue', 'unknown']);
    });

    test('of an earlier release has no answer, and a refusal is not taken for that', () async {
      final (old, _) = serverOf(
        (r) => http.Response(
          jsonEncode({
            'code': PgCode.pgrstFunctionNotFound,
            'message': 'Could not find the function public.${r.url.pathSegments.last}(p_workspace_id, p_year) in the schema cache',
          }),
          404,
          headers: {'content-type': 'application/json'},
          request: r,
        ),
      );
      expect(await old.read(ask), isNull);
      final (refusing, _) = serverOf(
        (r) => http.Response(jsonEncode({'code': DkCode.dkn01, 'message': 'no'}), 403, headers: {'content-type': 'application/json'}, request: r),
      );
      await expectLater(refusing.read(ask), throwsA(anything));
    });

    testWidgets('of an earlier release leaves the invoices, and the notice says the till is not in it', (tester) async {
      const missing = ValueKey('small-business-till-not-counted');
      await pump(
        tester,
        reader: _Server(),
        money: DemoMoney()..invoices.add(_invoice(2600000)),
        more: [enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.counterTillSessions})],
      );
      expect(find.byKey(_key), findsOneWidget);
      expect(find.byKey(missing), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await pump(tester, reader: _Server(), money: DemoMoney()..invoices.add(_invoice(2600000)));
      expect(find.byKey(_key), findsOneWidget);
      expect(find.byKey(missing), findsNothing, reason: 'a business without a till misses nothing');
    });
  });

  test('the Demo keeps what was confirmed', () async {
    final money = DemoMoney()..invoices.add(_invoice(2600000));
    money.invoiceMatchesStore['inv'] = InvoiceMatch(
      invoiceId: 'inv', paidCents: 2600000, resolution: 'exact', matchedAt: DateTime(kTestNow.year, 3, 5),
    );
    final ask = (workspaceId: 'ws-1', country: 'DE', currency: 'EUR', year: kTestNow.year);
    final read = await DemoSmallBusinessTurnover.of(money).read(ask);
    final key = read!.limits.singleWhere((l) => l.passedOn != null).key;
    await DemoSmallBusinessTurnover.of(money).tellTill(ask, key);
    final again = await DemoSmallBusinessTurnover.of(money).read(ask);
    expect(again!.limits.singleWhere((l) => l.key == key).tillTold, isTrue);
  });
}
