// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order two linked businesses share, on the page of either: how the two documents stand, what differs, what the other
// business asks, and the answers to it.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_card.dart';
import 'package:deskilo/features/money/presentation/orders/counterpart_send_back.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/counterpart_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _phone = Size(390, 844), _desk = Size(1440, 900);

/// The terms of a document over [quantity] mats; [match] is the line of the reader's own document.
CounterpartTerms _terms(num quantity, {String? match}) => CounterpartTerms(
  reference: 'SO-4',
  currency: 'EUR',
  netCents: (quantity * 1000).round(),
  lines: [CounterpartLine(id: 'l1', description: 'Mats', quantity: quantity, unitPriceCents: 1000, match: match)],
);

/// What the document of the open business states, and the other one's.
final _mine = CounterpartStatement(state: CounterpartDocumentState.stands, terms: _terms(3));
final _theirs = CounterpartStatement(
  state: CounterpartDocumentState.stands,
  digest: 'd1',
  terms: _terms(5, match: 'l1'),
);

/// A change [side] asks for: five mats, or with [cancel] that the order is cancelled.
CounterpartAsk _ask(CounterpartSide side, {bool canAnswer = true, bool cancel = false, DateTime? agreedAt}) =>
    CounterpartAsk(
      id: 'a1',
      number: 2,
      side: side,
      kind: cancel ? CounterpartAskKind.cancel : CounterpartAskKind.revise,
      madeAt: DateTime(2026, 12, 23),
      reason: 'The hall is larger',
      terms: cancel ? null : _terms(5, match: 'l1'),
      agreedAt: agreedAt,
      canAnswer: canAnswer,
    );

/// The two differ for [reason], and nothing waits.
CounterpartSync _differs([CounterpartSyncReason reason = CounterpartSyncReason.terms, CounterpartStatement? theirs]) =>
    CounterpartSync(state: CounterpartSyncState.diverged, reason: reason, mine: _mine, theirs: theirs ?? _theirs);

/// A server with one joined order the open business reads as [side]. It keeps what it is told with the request, loses the
/// first answer where [loses] is set, and refuses with [refusal].
class _Server implements CounterpartRepository {
  _Server(this.sync, {this.side = CounterpartSide.buyer, this.loses = false, this.refusal, this.ended = false});

  CounterpartSync sync;
  final CounterpartSide side;
  final bool loses;
  final PostgrestException? refusal;
  final bool ended;

  /// The commands with their requests, in order.
  final List<(String, String)> told = [];

  /// Keeps [command]; carried out, the two documents agree.
  Future<void> _tell(String command, String requestId) async {
    told.add((command, requestId));
    if (refusal case final refused?) throw refused;
    if (loses && told.length == 1) throw Exception('Connection closed before full header was received');
    sync = CounterpartSync(state: CounterpartSyncState.inSync, mine: _mine, theirs: _mine);
  }

  @override
  Future<List<Counterpart>?> of(String workspaceId) async => [
    Counterpart(
      id: 'c1',
      side: side,
      partner: 'Boismont',
      partnerId: 'partner',
      origin: CounterpartKind.salesOrder,
      received: side == CounterpartSide.buyer,
      state: ended ? CounterpartState.ended : CounterpartState.linked,
      version: 1,
      revision: 1,
      terms: _terms(3),
      proposedAt: DateTime(2026, 12, 22),
      accepted: true,
      documents: {
        side == CounterpartSide.buyer ? CounterpartKind.purchaseOrder : CounterpartKind.salesOrder: 'doc',
      },
      sync: sync,
    ),
  ];

  @override
  Future<void> acceptChange(String workspaceId, CounterpartAsk ask, {required String requestId}) =>
      _tell('accept ${ask.id} ${ask.number}', requestId);

  @override
  Future<void> refuseChange(String workspaceId, CounterpartAsk ask, {required String reason, required String requestId}) =>
      _tell('refuse ${ask.id} ${ask.number}: $reason', requestId);

  @override
  Future<void> takeTheirs(String workspaceId, String id, {required String digest, required String requestId}) =>
      _tell('take $id $digest', requestId);

  @override
  Future<void> sendMine(String workspaceId, String id, {required String requestId}) => _tell('send $id', requestId);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Lets the reads and frames of one step finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the card of the document [server] answers for in [size]; [may] are the rights of the open person.
Future<void> _open(
  WidgetTester tester,
  _Server server, {
  Size size = _phone,
  bool draftOpen = false,
  Set<WorkspacePermission> may = const {WorkspacePermission.issueInvoices, WorkspacePermission.managePurchases},
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final buys = server.side == CounterpartSide.buyer;
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: CounterpartCard(
          key: UniqueKey(),
          workspaceId: 'ws',
          kind: buys ? CounterpartKind.purchaseOrder : CounterpartKind.salesOrder,
          documentId: 'doc',
          partyId: 'party',
          revision: 1,
          draftOpen: draftOpen,
        ),
      ),
    ),
    overrides: [
      ...standardTestOverrides(),
      enabledFeaturesProvider.overrideWith(
        (ref) async => {
          WorkspaceFeature.salesOrders,
          WorkspaceFeature.billingCustomers,
          WorkspaceFeature.purchases,
          WorkspaceFeature.purchaseOrders,
          WorkspaceFeature.interWorkspaceOrders,
        },
      ),
      billingCustomerRepositoryProvider.overrideWithValue(FakeBillingCustomerRepository()),
      billingCustomersReadableProvider.overrideWithValue(true),
      counterpartRepositoryProvider.overrideWithValue(server),
      billingPartyLinksProvider.overrideWith((ref, workspaceId) async => const []),
      partyLinksProvider.overrideWith((ref, key) async => const []),
      myPermissionsProvider.overrideWithValue(may),
    ],
  );
  await _settle(tester);
}

/// What the card says of the two documents.
String _said(WidgetTester tester) => tester.widget<Text>(_key('counterpart-sync')).data!;

/// The part of the page with [key].
Finder _key(String key) => find.byKey(ValueKey(key));

final _accept = _key('counterpart-change-accept'), _back = _key('counterpart-change-back');
final _take = _key('counterpart-take'), _send = _key('counterpart-send-mine');

/// Presses [button] and lets its answer arrive.
Future<void> _press(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.tap(button);
  await _settle(tester);
}

void main() {
  testWidgets('every state and every reason has its own words', (tester) async {
    final words = <String>{};
    for (final reason in CounterpartSyncReason.values) {
      await _open(tester, _Server(_differs(reason)));
      final said = _said(tester);
      expect(said, isNot(contains(reason.name == 'terms' ? '_' : 'null')), reason: reason.name);
      // a reason this app does not know is said as a difference without its cause
      if (reason != CounterpartSyncReason.unknown) expect(words.add(said), isTrue, reason: reason.name);
    }
    await _open(tester, _Server(CounterpartSync(state: CounterpartSyncState.inSync, mine: _mine, theirs: _mine)));
    expect(words.add(_said(tester)), isTrue);
    expect(_key('counterpart-differs'), findsNothing);
    for (final side in CounterpartSide.values) {
      await _open(tester, _Server(CounterpartSync(
        state: side == CounterpartSide.seller ? CounterpartSyncState.pendingBuyer : CounterpartSyncState.pendingSeller,
        mine: _mine,
        theirs: _theirs,
        asks: [_ask(side, canAnswer: side == CounterpartSide.seller)],
      )));
      expect(words.add(_said(tester)), isTrue);
    }
  });

  for (final size in [_phone, _desk]) {
    testWidgets('what differs stands mine beside theirs at ${size.width}', (tester) async {
      await _open(tester, _Server(_differs()), size: size);
      final (mine, theirs) = (tester.getRect(_key('counterpart-mine')), tester.getRect(_key('counterpart-theirs')));
      if (size == _phone) {
        expect(theirs.top, greaterThanOrEqualTo(mine.bottom));
      } else {
        expect((theirs.top, theirs.left >= mine.right), (mine.top, true));
      }
      expect(find.descendant(of: _key('counterpart-card'), matching: find.byType(FilledButton)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a change is accepted by its number at ${size.width}', (tester) async {
      final server = _Server(CounterpartSync(
        state: CounterpartSyncState.pendingBuyer,
        mine: _mine,
        theirs: _theirs,
        asks: [_ask(CounterpartSide.seller)],
      ));
      await _open(tester, server, size: size);
      expect(find.textContaining('The hall is larger'), findsOneWidget);
      expect(find.text('Mats: quantity 5, was 3'), findsOneWidget);
      expect(find.descendant(of: _key('counterpart-card'), matching: find.byType(FilledButton)), findsOneWidget);
      await _press(tester, _accept);
      expect(server.told.single.$1, 'accept a1 2');
      expect((_accept.evaluate().length, _key('counterpart-said').evaluate().length), (0, 0));
    });
  }

  testWidgets('the help of the card is about a change, or about what differs', (tester) async {
    Future<String?> anchor(CounterpartSync sync) async {
      await _open(tester, _Server(sync));
      return tester.widget<HelpDot>(find.descendant(of: _key('counterpart-card'), matching: find.byType(HelpDot))).anchor;
    }

    final agreed = CounterpartSync(state: CounterpartSyncState.inSync, mine: _mine, theirs: _theirs);
    expect(await anchor(agreed), 'user.money.orders.changes');
    expect(await anchor(_differs()), 'user.money.orders.differ');
  });

  testWidgets('a change goes back with a reason, and not without one', (tester) async {
    final server = _Server(CounterpartSync(
      state: CounterpartSyncState.pendingBuyer, mine: _mine, theirs: _theirs, asks: [_ask(CounterpartSide.seller)],
    ));
    await _open(tester, server);
    await _press(tester, _back);
    await _press(tester, _key('counterpart-reason-send'));
    expect(server.told, isEmpty);
    await tester.enterText(find.descendant(of: _key('counterpart-reason'), matching: find.byType(EditableText)), 'Three are enough');
    await _press(tester, _key('counterpart-reason-send'));
    expect(server.told.single.$1, 'refuse a1 2: Three are enough');
  });

  testWidgets('a reason that is not sent refuses nothing', (tester) async {
    await _open(tester, _Server(_differs()));
    final asked = askLinkedOrderReason(
      tester.element(_key('counterpart-card')),
      action: 'Send back',
      words: (hint: 'Boismont reads it', label: 'Your reason', missing: 'Write a reason.'),
      send: (_, _) async => fail('nothing was sent'),
    );
    await _settle(tester);
    expect(_key('counterpart-reason'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await _settle(tester);
    expect((await asked, _key('counterpart-reason').evaluate().length), (null, 0));
  });

  testWidgets('theirs is taken as it was read, and mine is sent', (tester) async {
    final server = _Server(_differs());
    await _open(tester, server);
    await _press(tester, _take);
    expect((server.told.single.$1, _take.evaluate().length), ('take c1 d1', 0));
    final other = _Server(_differs());
    await _open(tester, other);
    await _press(tester, _send);
    expect(other.told.single.$1, 'send c1');
  });

  testWidgets('a lost answer is asked again with the same request', (tester) async {
    final server = _Server(_differs(), loses: true);
    await _open(tester, server);
    await _press(tester, _take);
    expect(_key('counterpart-said'), findsOneWidget);
    await _press(tester, _take);
    expect((server.told.length, server.told.first), (2, server.told.last));
    expect(_key('counterpart-said'), findsNothing);
  });

  testWidgets('a refusal is said on the card, also while an e-mail of the order is on its way', (tester) async {
    final words = <String>{};
    for (final (code, detail) in [
      (DkCode.dkq20, 'stale'),
      (DkCode.dkq20, 'draft_open'),
      (DkCode.dkq22, 'no_link'),
      (PgCode.objectNotInPrerequisiteState, null),
    ]) {
      await _open(tester, _Server(_differs(), refusal: PostgrestException(message: 'no', code: code, details: detail)));
      await _press(tester, _take);
      expect(words.add(tester.widget<Text>(_key('counterpart-said')).data!), isTrue, reason: '$code $detail');
    }
  });

  testWidgets('the seller reads that an accepted change waits in a draft, and accepts it again once that is gone', (tester) async {
    final sync = CounterpartSync(
      state: CounterpartSyncState.pendingSeller,
      mine: _mine,
      theirs: _theirs,
      asks: [_ask(CounterpartSide.buyer, agreedAt: DateTime(2026, 12, 24))],
    );
    await _open(tester, _Server(sync, side: CounterpartSide.seller), draftOpen: true);
    expect((_key('counterpart-agreed').evaluate().length, _accept.evaluate().length), (1, 0));
    await _open(tester, _Server(sync, side: CounterpartSide.seller));
    expect((_key('counterpart-agreed').evaluate().length, _accept.evaluate().length), (0, 1));
  });

  testWidgets('a cancellation says that the own order is cancelled with it', (tester) async {
    await _open(tester, _Server(CounterpartSync(
      state: CounterpartSyncState.pendingBuyer, mine: _mine, theirs: _theirs, asks: [_ask(CounterpartSide.seller, cancel: true)],
    )));
    expect(find.descendant(of: _accept, matching: find.text('Cancel my order too')), findsOneWidget);
  });

  testWidgets('without the right there is nothing, and once the link ended no terms of theirs and no button', (tester) async {
    await _open(tester, _Server(_differs()), may: const {});
    expect(_key('counterpart-card'), findsNothing);
    final gone = CounterpartSync(state: CounterpartSyncState.diverged, reason: CounterpartSyncReason.terms, mine: _mine);
    await _open(tester, _Server(gone, ended: true));
    expect(_key('counterpart-card'), findsOneWidget);
    for (final part in [_key('counterpart-theirs'), _take, _send, _accept, _back]) {
      expect(part, findsNothing);
    }
  });

  testWidgets('a change that waits says why, in the words of its reason', (tester) async {
    const five = LinkAutoLimit(percentTenths: 50), hundred = LinkAutoLimit(cents: 10000);
    WeighedChange total(int now) => WeighedChange(limit: five, asks: LimitReason.total, was: 50000, now: now);
    WeighedChange line(LimitReason why, num was, num now, [LinkAutoLimit limit = five]) =>
        WeighedChange(limit: limit, asks: why, line: 'Mats', was: was, now: now, overAmount: limit.cents != null);
    final words = <(WeighedChange, String)>[
      (total(75000), 'The total rises from €500.00 to €750.00. That is more than the 5% you take over by yourself.'),
      (total(25000), 'The total falls from €500.00 to €250.00. That is more than the 5% you take over by yourself.'),
      (
        line(LimitReason.price, 1000, 1200),
        'The price of Mats goes from €10.00 to €12.00. That is more than the 5% you take over by yourself.',
      ),
      (
        line(LimitReason.price, 5000, 10000, hundred),
        'The price of Mats goes from €50.00 to €100.00. For the quantity first sent, that comes to more than the €100.00 you take over by yourself.',
      ),
      (
        line(LimitReason.quantity, 3, 5),
        'The quantity of Mats goes from 3 to 5. That is more than the 5% you take over by yourself.',
      ),
      (
        line(LimitReason.quantity, 10, 15, hundred),
        'The quantity of Mats goes from 10 to 15. At the price first sent, that comes to more than the €100.00 you take over by yourself.',
      ),
      (line(LimitReason.lineNew, 0, 0), 'Mats is a new line. That always asks you.'),
      (line(LimitReason.lineGone, 0, 0), 'Mats is no longer on the order. That always asks you.'),
      (line(LimitReason.thing, 0, 0), 'Mats is another item, variant or unit than before. That always asks you.'),
      (line(LimitReason.currency, 0, 0), 'The currency is another one. That always asks you.'),
      (line(LimitReason.unknown, 0, 0), 'Something changed that no limit measures. That always asks you.'),
      (
        const WeighedChange(limit: LinkAutoLimit(), asks: LimitReason.noLimit),
        'You have set no limit, so every change asks you.',
      ),
    ];
    expect({for (final (weighed, _) in words) weighed.asks}, LimitReason.values.toSet(), reason: 'no reason is left out');
    for (final (weighed, said) in words) {
      final ask = CounterpartAsk(
        id: 'a1',
        number: 2,
        side: CounterpartSide.seller,
        kind: CounterpartAskKind.revise,
        madeAt: DateTime(2026, 12, 23),
        terms: _terms(5, match: 'l1'),
        weighed: weighed,
        canAnswer: true,
      );
      await _open(
        tester,
        _Server(CounterpartSync(state: CounterpartSyncState.diverged, mine: _mine, theirs: _theirs, asks: [ask])),
      );
      expect(tester.widget<Text>(_key('counterpart-why')).data, said);
    }
  });

  testWidgets('the history of a change taken over by itself says within which limit', (tester) async {
    for (final (limit, said) in const [
      (LinkAutoLimit(percentTenths: 50), 'within your limit of 5%'),
      (LinkAutoLimit(cents: 10000), 'within your limit of €100.00'),
    ]) {
      final answered = CounterpartAnswered(
        side: CounterpartSide.seller,
        kind: CounterpartAskKind.revise,
        applied: true,
        answeredAt: DateTime(2026, 12, 24),
        automatic: true,
        weighed: WeighedChange(limit: limit),
      );
      await _open(
        tester,
        _Server(CounterpartSync(state: CounterpartSyncState.inSync, mine: _mine, theirs: _mine, answered: [answered])),
      );
      expect(tester.widget<Text>(_key('counterpart-by-itself')).data, contains(said));
    }
  });
}
