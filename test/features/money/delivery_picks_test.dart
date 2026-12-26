// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which line a scanned lot or piece belongs to, and why one is not taken, before anything is sent.
import 'package:deskilo/features/money/domain/delivery_facts.dart';
import 'package:deskilo/features/money/domain/delivery_picks.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

ScannedGoods _piece(String code, {String item = 'drill', Map<String, String>? places = const {'p1': 'MAIN'}}) =>
    ScannedGoods(kind: ScannedGoodsKind.piece, code: code, itemId: item, places: places);

const _drill = LineTracking(itemId: 'drill', byPiece: true);
const _milk = LineTracking(itemId: 'milk');

void main() {
  late DeliveryPicks picks;
  setUp(() => picks = DeliveryPicks());

  /// Scans [goods] for a delivery of one line of two drills and one of milk.
  ScanAnswer scan(ScannedGoods goods, {Map<String, LineTracking> lines = const {'l1': _drill, 'l2': _milk}, String? at = 'p1'}) =>
      picks.scan(goods, lines, missing: (l) => lines[l]!.byPiece ? 2 - picks.of(l).length : null, placeId: at);

  /// The problem [answer] says.
  PickProblem? why(ScanAnswer answer) => answer is ScanRefused ? answer.problem : null;

  test('pieces are named for their line until it has them all, and one can be taken back', () {
    expect(scan(_piece('A')), isA<ScanTaken>());
    expect(why(scan(_piece('A'))), PickProblem.twice);
    expect(scan(_piece('B')), isA<ScanTaken>());
    expect(why(scan(_piece('C'))), PickProblem.complete);
    picks.drop(picks.of('l1').first);
    expect(picks.of('l1').map((p) => p.toJson()), [{'tag': 'B'}]);
  });

  test('a code that cannot leave says why', () {
    expect(why(scan(const ScannedGoods(kind: ScannedGoodsKind.unknown, code: 'X'))), PickProblem.unknown);
    expect(why(scan(_piece('A', item: 'saw'))), PickProblem.otherItem);
    expect(why(scan(const ScannedGoods(kind: ScannedGoodsKind.item, code: 'D', itemId: 'drill'))), PickProblem.itemOnly);
    expect(why(scan(const ScannedGoods(kind: ScannedGoodsKind.lot, code: 'L', itemId: 'drill', lotId: 'x'))), PickProblem.needsPiece);
    expect(why(scan(_piece('A', places: const {}))), PickProblem.gone);
    expect(why(scan(_piece('A', places: const {'p2': 'NORTH'}))), PickProblem.elsewhere);
  });

  test('a line whose document names its goods takes no scan', () {
    const named = LineTracking(itemId: 'drill', byPiece: true, named: true);
    expect(why(scan(_piece('A'), lines: const {'l1': named})), PickProblem.otherItem);
  });

  test('a code that fits two lines is asked about', () {
    final answer = scan(_piece('A'), lines: const {'l1': _drill, 'l3': _drill});
    expect((answer as ScanAsks).lineIds, ['l1', 'l3']);
    picks.take(answer.goods, 'l3', byPiece: true);
    expect(picks.of('l3'), hasLength(1));
  });

  test('another place takes back what does not lie there', () {
    scan(_piece('A'));
    scan(_piece('B', places: const {'p1': 'MAIN', 'p2': 'NORTH'}));
    expect(picks.moveTo('p2').map((p) => p.goods.code), ['A']);
    expect(picks.of('l1').map((p) => p.goods.code), ['B']);
  });

  test('goods in the usual place alone ask nothing; in two others and not there, the place must be said', () {
    const main = DeliveryPlace(id: 'p1', code: 'MAIN', name: '', lineIds: {'l1'});
    const north = DeliveryPlace(id: 'p2', code: 'NORTH', name: '', lineIds: {'l2'});
    const south = DeliveryPlace(id: 'p3', code: 'SOUTH', name: '', lineIds: {'l2'});
    const facts = DeliveryFacts(salePlace: main, places: [main, north, south]);
    expect(facts.choicesFor(['l1']), isEmpty);
    expect(facts.placeFor(['l1'], 'p2'), isNull);
    expect(facts.mustChoose(['l2']), isTrue);
    expect(facts.placeFor(['l2'], null), isNull);
    expect(facts.placeFor(['l2'], 'p3')?.id, 'p3');
  });

  test('the facts of the server: days, places to choose from, pieces of a unit', () {
    final facts = DeliveryFacts.fromJson(const {
      'today': '2026-12-20',
      'since': '2026-12-18',
      'sale_place': {'id': 'p1', 'code': 'MAIN', 'name': 'Main store'},
      'places': [
        {'id': 'p1', 'code': 'MAIN', 'name': 'Main store', 'lines': ['l1']},
        {'id': 'p2', 'code': 'NORTH', 'name': '', 'lines': ['l1', 'l2']},
      ],
      'lines': {'l1': {'item_id': 'drill', 'mode': 'serial', 'by_piece': true, 'pieces_per_unit': '12'}},
      'delivered': {'l1': [{'delivery_id': 'd1', 'delivered_on': '2026-12-19', 'lot': 'L7', 'tag': 'A', 'quantity': '1', 'unit': 'C62'}]},
    });
    expect(facts.today, DateTime(2026, 12, 20));
    expect(facts.choicesFor(['l1']).map((p) => p.title), ['MAIN · Main store', 'NORTH']);
    // l2 lies in one other place than the usual one: that one is proposed
    expect(facts.choicesFor(['l2']).map((p) => p.code), ['NORTH']);
    expect(facts.placeFor(['l2'], null)?.id, 'p2');
    expect(facts.placeFor(['l1'], null), isNull);
    expect(facts.placeFor(['l1'], 'p2')?.id, 'p2');
    expect(facts.mustChoose(['l1']), isFalse);
    expect(facts.lines['l1']!.piecesOf(ExactQuantity.parse('2')), 24);
    expect(facts.lines['l1']!.piecesOf(ExactQuantity.parse('0.3')), isNull);
    expect(facts.delivered['l1']!.single.tag, 'A');
  });
}
