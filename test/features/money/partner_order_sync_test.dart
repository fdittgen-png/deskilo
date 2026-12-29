// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How the two documents of a shared order stand, without a page: what the server's row says, what is offered for it, and
// one request per intent.
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/counterpart_commands.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:flutter_test/flutter_test.dart';

/// The terms of one side: three mats, or [quantity] of them, in [currency].
Map<String, Object?> _terms({String quantity = '3', String currency = 'EUR', String? match}) => {
  'reference': 'SO-4', 'currency': currency, 'net_cents': 210000, 'wanted_on': '2026-12-30',
  'lines': [
    {'id': 'l1', 'description': 'Mats', 'quantity': quantity, 'unit_price_cents': 70000, 'match': ?match},
  ],
};

/// A row of `counterparts_v1` of a joined order the buyer reads, with [more] of what the server says of the two.
Counterpart _row(Map<String, Object?> more) => Counterpart.fromJson({
  'id': 'c1', 'side': 'buyer', 'partner_name': 'Boismont', 'origin': 'sales_order', 'received': true,
  'state': 'linked', 'version': 1, 'revision': 1, 'proposed_at': '2026-12-22T09:00:00Z', 'payload': _terms(),
  ...more,
});

/// How a joined order stands that differs for [reason], with [mine] and [theirs] as the state of each document.
CounterpartSync _differs(
  String reason, {
  String mine = 'stands',
  String? theirs = 'stands',
  String currency = 'EUR',
}) => _row({
  'sync_state': 'diverged', 'sync_reason': reason,
  'mine': {'state': mine, 'terms': _terms()},
  'theirs': ?theirs == null ? null : {'state': theirs, 'digest': 'd1', 'terms': _terms(quantity: '5', currency: currency)},
}).sync!;

/// Loses the first answer of each command and keeps the requests it was asked with.
class _LosesFirstAnswer implements CounterpartRepository {
  final Map<String, List<String>> requests = {};

  /// Keeps [requestId] under [command]; the first answer of each never arrives.
  Future<void> _asked(String command, String requestId) async {
    final asked = requests.putIfAbsent(command, () => [])..add(requestId);
    if (asked.length == 1) throw Exception('Connection closed before full header was received');
  }

  @override
  Future<void> acceptChange(String workspaceId, CounterpartAsk ask, {required String requestId}) =>
      _asked('accept ${ask.id} ${ask.number}', requestId);

  @override
  Future<void> refuseChange(String workspaceId, CounterpartAsk ask, {required String reason, required String requestId}) =>
      _asked('refuse $reason', requestId);

  @override
  Future<void> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  }) => _asked('wish ${lines.single.quantity}', requestId);

  @override
  Future<void> takeTheirs(String workspaceId, String id, {required String digest, required String requestId}) =>
      _asked('take $digest', requestId);

  @override
  Future<void> sendMine(String workspaceId, String id, {required String requestId}) => _asked('send', requestId);

  @override
  Future<LinkAutoAccept?> setAutoAccept(String workspaceId, String linkId, {required bool on, required String requestId}) async {
    await _asked('auto $on', requestId);
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  test('a joined order is read with both documents, what waits and what was answered', () {
    final sync = _row({
      'sync_state': 'pending_buyer', 'sync_reason': 'billed', 'sync_detail': {'line': 1, 'bill': 'F-77'},
      'mine': {'state': 'stands', 'terms': _terms()},
      'theirs': {'state': 'stands', 'digest': 'd1', 'terms': _terms(quantity: '5', match: '1')},
      'changes': [
        {
          'id': 'a1', 'number': 2, 'side': 'seller', 'kind': 'revise', 'made_at': '2026-12-23T09:00:00Z',
          'reason': 'Sold out', 'can_answer': true, 'terms': _terms(quantity: '5', match: '1'),
        },
        {'id': 'a2', 'number': 1, 'side': 'buyer', 'kind': 'cancel', 'made_at': '2026-12-23T09:00:00Z', 'can_answer': false},
      ],
      'answered': [
        {'number': 1, 'side': 'seller', 'kind': 'revise', 'state': 'refused', 'refusal': 'received', 'answered_at': '2026-12-23T08:00:00Z'},
      ],
    }).sync!;
    expect((sync.state, sync.reason, sync.lineNo, sync.bill), (
      CounterpartSyncState.pendingBuyer, CounterpartSyncReason.billed, 1, 'F-77',
    ));
    expect((sync.mine.terms?.lines.single.quantity, sync.theirs?.terms?.lines.single.match), (3, '1'));
    expect((sync.toAnswer?.id, sync.toAnswer?.number, sync.toAnswer?.reason), ('a1', 2, 'Sold out'));
    expect((sync.asks.last.kind, sync.asks.last.terms), (CounterpartAskKind.cancel, null));
    expect((sync.answered.single.applied, sync.answered.single.refusal), (false, CounterpartSyncReason.received));
  });

  test('a server that does not compare the two says nothing of them', () {
    expect(_row({'sync_state': 'in_sync'}).sync, isNull);
    expect(_row(const {}).sync, isNull);
  });

  test('a line the buyer wishes for has no price until the seller says it, and a closed order may have no line', () {
    final wished = CounterpartTerms.fromJson(const {
      'currency': 'EUR',
      'lines': [{'id': 'n1', 'description': 'Straps', 'quantity': '2'}],
    });
    expect((wished.priced, wished.lines.single.priced), (false, false));
    expect(CounterpartTerms.fromJson(const {'currency': 'EUR'}).lines, isEmpty);
  });

  test('a line that names a variant is read with it, once', () {
    String read(String text) => CounterpartTerms.fromJson({
      'currency': 'EUR',
      'lines': [{'id': '1', 'description': text, 'variant': 'Colour: Red', 'quantity': '2'}],
    }).lines.single.description;
    expect(read('Shirt'), 'Shirt · Colour: Red');
    expect(read('Shirt · Colour: Red'), 'Shirt · Colour: Red');
  });

  test('theirs is taken and mine is sent only where the server would do it', () {
    (bool, bool) offers(CounterpartSync s) => (s.canTake, s.canSend);
    expect(offers(_differs('terms')), (true, true));
    expect(offers(_differs('billed')), (true, true));
    for (final done in ['received', 'closed', 'delivered', 'invoiced']) {
      expect(offers(_differs(done)), (false, true), reason: done);
    }
    expect(offers(_differs('currency', currency: 'CHF')), (false, false));
    expect(offers(_differs('cancelled', theirs: 'cancelled')), (true, false));
    expect(offers(_differs('cancelled', mine: 'cancelled')), (false, true));
    expect(offers(_differs('price', theirs: 'unstated')), (false, true));
    expect(offers(_differs('price', mine: 'unstated')), (true, false));
    expect(offers(_differs('terms', theirs: null)), (false, false));
  });

  test('what a newer server says offers nothing', () {
    final sync = _row({
      'sync_state': 'on_hold', 'mine': {'state': 'parked'},
      'theirs': {'state': 'stands', 'digest': 'd', 'terms': _terms()},
      'changes': [
        {'id': 'a', 'number': 1, 'side': 'seller', 'kind': 'swap', 'made_at': '2026-12-23T09:00:00Z', 'can_answer': true},
      ],
    }).sync!;
    expect((sync.state, sync.mine.state), (CounterpartSyncState.unknown, CounterpartDocumentState.unknown));
    expect((sync.toAnswer, sync.canTake, sync.canSend), (null, false, false));
    final reason = _differs('weather');
    expect((reason.reason, reason.canTake, reason.canSend), (CounterpartSyncReason.unknown, false, false));
  });

  test('a lost answer is asked again with the same request, and an answered one is not kept', () async {
    final server = _LosesFirstAnswer();
    final commands = CounterpartCommands(server);
    final order = _row({'mine': {'state': 'stands'}, 'theirs': {'state': 'stands', 'digest': 'd1'}});
    final ask = CounterpartAsk(
      id: 'a1', number: 2, side: CounterpartSide.seller, kind: CounterpartAskKind.revise, madeAt: DateTime(2026, 12, 23),
    );
    final intents = <Future<CommandOutcome<Object?>> Function()>[
      () => commands.acceptChange('w', ask),
      () => commands.refuseChange('w', ask, 'too late'),
      () => commands.wish('w', 'c1', revision: 1, wantedOn: null, lines: [
        (id: '1', quantity: 2, description: '', unit: '', articleCode: ''),
      ]),
      () => commands.takeTheirs('w', order),
      () => commands.sendMine('w', 'c1'),
      () => commands.setAutoAccept('w', 'link', on: true),
    ];
    for (final intent in intents) {
      expect(await intent(), isA<CommandUnreached<Object?>>());
      expect(await intent(), isA<CommandDone<Object?>>());
      expect(await intent(), isA<CommandDone<Object?>>());
    }
    expect(server.requests.keys, ['accept a1 2', 'refuse too late', 'wish 2', 'take d1', 'send', 'auto true']);
    for (final MapEntry(key: command, value: asked) in server.requests.entries) {
      expect((asked[0] == asked[1], asked[1] == asked[2]), (true, false), reason: command);
    }
  });
}
