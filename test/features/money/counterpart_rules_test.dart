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
         'payload': {'reference': 'Q-7', 'currency': 'EUR', 'net_cents': 0, 'lines': <Object?>[]}},
      ],
      'lines': [{'id': 'l1', 'item_id': null, 'item': 'unmapped'}],
    });
    expect((row.side, row.state, row.canAnswer), (CounterpartSide.buyer, CounterpartState.proposed, true));
    expect(row.terms.lines.single.netCents, 210000);
    expect(row.terms.lines.single.unit, 'Piece');
    expect(row.versions.single.reason, 'Fewer mats');
    expect(row.items['l1']?.state, CounterpartLineItem.unmapped);
  });

  test('what changed is the changed line, the added one and the removed one', () {
    final forward = changesOf(_terms([_mats]), _terms([_fewer, _blocks]));
    expect(forward, hasLength(2));
    expect(forward.first, isA<LineChanged>().having((c) => (c.before.quantity, c.after.quantity), 'quantity', (5, 3)));
    expect(forward.last, isA<LineAdded>());
    expect(changesOf(_terms([_mats, _blocks]), _terms([_mats])).single, isA<LineRemoved>());
    expect(changesOf(_terms([_mats]), _terms([_mats])), isEmpty);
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
