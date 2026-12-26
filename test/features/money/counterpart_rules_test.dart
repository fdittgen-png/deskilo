// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The shared orders of two linked businesses without a page: what the server's row says, what changed between two
// versions, one request per intent, and the rules the Demo keeps.
import 'package:deskilo/core/demo/data/fake_counterparts.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/counterpart_commands.dart';
import 'package:deskilo/features/money/domain/counterpart.dart';
import 'package:flutter_test/flutter_test.dart';

const _mats = CounterpartLine(id: 'l1', description: 'Mats', quantity: 5, unitPriceCents: 70000, articleCode: 'M-1');
const _fewer = CounterpartLine(id: 'l1', description: 'Mats', quantity: 3, unitPriceCents: 70000, articleCode: 'M-1');
const _blocks = CounterpartLine(id: 'l2', description: 'Blocks', quantity: 6, unitPriceCents: 16900);

/// The terms of a quote with [lines].
CounterpartTerms _terms(List<CounterpartLine> lines) => CounterpartTerms(
  reference: 'Q-7',
  currency: 'EUR',
  netCents: lines.fold(0, (sum, l) => sum + l.netCents),
  lines: lines,
);

/// A repository in which the seller proposed a quote of 3,500.00 net; [made] counts the orders the buyer got.
FakeCounterpartRepository _proposed(List<String> made) => FakeCounterpartRepository(
  names: (id) => id == 'seller' ? 'Boismont' : 'Coworkonti',
  clock: () => DateTime(2026, 12, 22),
  make: (workspaceId, proposal, request) async {
    made.add(request);
    return (kind: CounterpartKind.purchaseOrder, documentId: 'order-${made.length}');
  },
)..seed(between: (seller: 'seller', buyer: 'buyer'), kind: CounterpartKind.quote, documentId: 'q1', terms: _terms([_mats]));

/// Loses the answer to the first acceptance after it was carried out.
class _LosesFirstAnswer implements CounterpartRepository {
  _LosesFirstAnswer(this._inner);

  final CounterpartRepository _inner;
  final List<String> requests = [];

  @override
  Future<MadeCounterpart> accept(String workspaceId, String id, {required int version, required String requestId}) async {
    requests.add(requestId);
    final made = await _inner.accept(workspaceId, id, version: version, requestId: requestId);
    if (requests.length == 1) throw Exception('Connection closed before full header was received');
    return made;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The detail of the refusal [outcome] carries.
Object? _detail(CommandOutcome<Object?> outcome) => (outcome as CommandRefused).refusal.details;

void main() {
  test('a row of the server is read with its versions, documents and items', () {
    final row = Counterpart.fromJson(const {
      'id': 'c1', 'side': 'buyer', 'partner_name': 'Boismont', 'origin': 'quote', 'received': true,
      'state': 'proposed', 'can_answer': true, 'can_add_items': true, 'version': 2, 'revision': 3,
      'proposed_at': '2026-12-22T09:00:00Z', 'reason': '', 'documents': <String, Object?>{},
      'payload': {
        'reference': 'Q-7', 'currency': 'EUR', 'net_cents': 210000, 'valid_until': '2027-01-10',
        'lines': [
          {'id': 'l1', 'description': 'Mats', 'quantity': '3', 'unit': {'code': 'piece', 'label': 'Piece'},
           'unit_price_cents': 70000, 'article_code': 'M-1'},
        ],
      },
      'versions': [
        {'version': 1, 'revision': 1, 'proposed_at': '2026-12-20T09:00:00Z', 'reason': 'Fewer mats',
         'payload': {'reference': 'Q-7', 'currency': 'EUR', 'net_cents': 350000, 'lines': <Object?>[]},
         'change': {'net_cents_before': null, 'dates': null, 'added': ['l1', 'l0'], 'removed': <Object?>[], 'changed': <Object?>[]}},
        {'version': 2, 'revision': 3, 'proposed_at': '2026-12-22T09:00:00Z', 'reason': '',
         'payload': {'reference': 'Q-7', 'currency': 'EUR', 'net_cents': 210000, 'lines': <Object?>[]},
         'change': {'net_cents_before': 350000, 'dates': true, 'added': <Object?>[], 'removed': ['l0'], 'changed': ['l1']}},
      ],
      'lines': [{'id': 'l1', 'item_id': null, 'item': 'unmapped'}],
    });
    expect((row.side, row.state, row.canAnswer), (CounterpartSide.buyer, CounterpartState.proposed, true));
    expect(row.terms.lines.single.netCents, 210000);
    expect(row.terms.lines.single.unit, 'Piece');
    expect(row.partnerId, isNull, reason: 'a received proposal names its sender by name alone');
    expect(row.versions.first.reason, 'Fewer mats');
    expect(row.versions.first.change, isNull, reason: 'the first version changed nothing');
    final change = row.versions.last.change!;
    expect((change.netCentsBefore, change.dates), (350000, true));
    expect([change.added, change.removed, change.changed], [<String>[], ['l0'], ['l1']]);
    expect(row.items['l1']?.state, CounterpartLineItem.unmapped);
  });

  test('the Demo names what changed as the server does: the lines by their id, and the total before', () async {
    final fake = _proposed([]);
    for (final (i, lines) in const [[_fewer, _blocks], [_fewer]].indexed) {
      fake.seed(
        between: (seller: 'seller', buyer: 'buyer'), kind: CounterpartKind.quote, documentId: 'q1', revision: i + 2,
        terms: _terms(lines),
      );
    }
    final [first, second, third] = (await fake.of('buyer'))!.single.versions;
    expect(first.change, isNull);
    expect((second.change!.netCentsBefore, second.change!.dates), (350000, false));
    expect([second.change!.changed, second.change!.added], [['l1'], ['l2']]);
    expect([third.change!.removed, third.change!.changed], [['l2'], <String>[]]);
  });

  test('accepted again after a lost answer it is the same request and one order', () async {
    final made = <String>[];
    final fake = _proposed(made);
    final losing = _LosesFirstAnswer(fake);
    final commands = CounterpartCommands(losing);
    final proposal = (await fake.of('buyer'))!.single;
    expect(await commands.accept('buyer', proposal), isA<CommandUnreached<MadeCounterpart>>());
    final again = await commands.accept('buyer', proposal);
    expect((again as CommandDone<MadeCounterpart>).value.documentId, 'order-1');
    expect(losing.requests.toSet(), hasLength(1));
    expect(made, hasLength(1));
  });

  test('another business is another intent, and one the document is not for is refused', () async {
    final fake = FakeCounterpartRepository(
      names: (id) => id,
      clock: () => DateTime(2026, 12, 22),
      make: (_, _, _) async => (kind: CounterpartKind.purchaseOrder, documentId: 'order-1'),
      documentOf: (_, _, _) => (partners: {'first', 'second'}, revision: 1, terms: _terms([_mats])),
    );
    final commands = CounterpartCommands(fake);
    Future<CommandOutcome<void>> send(String partnerId) =>
        commands.propose('seller', CounterpartKind.quote, 'q1', partnerId: partnerId, revision: 1);
    expect(await send('first'), isA<CommandDone<void>>());
    expect(await send('second'), isA<CommandDone<void>>());
    expect((await fake.of('second'))!.single.state, CounterpartState.proposed);
    expect((await fake.of('first'))!.single.state, CounterpartState.ended, reason: 'one business has it at a time');
    expect(_detail(await send('stranger')), 'no_link');
  });

  test('an older version is refused, and an answered one too', () async {
    final made = <String>[];
    final fake = _proposed(made);
    final commands = CounterpartCommands(fake);
    final older = (await fake.of('buyer'))!.single;
    fake.seed(
      between: (seller: 'seller', buyer: 'buyer'), kind: CounterpartKind.quote, documentId: 'q1', revision: 2,
      terms: _terms([_fewer]),
    );
    expect(_detail(await commands.accept('buyer', older)), 'stale');
    expect(made, isEmpty);
    final current = (await fake.of('buyer'))!.single;
    expect(await commands.refuse('buyer', current, 'Fewer mats'), isA<CommandDone<void>>());
    expect(_detail(await commands.accept('buyer', current)), 'answered');
    expect((await fake.of('seller'))!.single.reason, 'Fewer mats');
  });
}
