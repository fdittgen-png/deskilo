// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 P4 -- the catalogue's effects of a till sale: a finalized sale writes the carnets and months' extensions it sold,
// a correction takes them back (the rule is the space's catalogue, demo_use_catalogue.dart); here, the lines handed to
// it, each by its id in the till's book and its whole units.
import '../money/demo_use_catalogue.dart' show DemoTillUnits, DemoUseCatalogue;
import 'demo_till_domain.dart';

/// [q] (an exact quantity) as whole units, or null when it is not a whole number.
int? _wholeUnits(String q) {
  final (units, one) = (counterQuantityUnits(q), counterQuantityUnits('1'));
  return units % one == 0 ? units ~/ one : null;
}

class DemoTillPasses {
  const DemoTillPasses(this._catalogue);

  final DemoUseCatalogue Function()? _catalogue;

  void _withPasses(void Function(DemoUseCatalogue c) f) => switch (_catalogue) {
    final p? => f(p()),
    null => null,
  };

  /// [receiptId]'s basket sold to [holder]: what the catalogue writes for the passes among its lines.
  void sold(
    String workspaceId,
    String? holder,
    String receiptId,
    List<TillLine>? basket,
  ) => _withPasses(
    (c) => c.soldAtTill(workspaceId, holder, _units(receiptId, basket)),
  );

  /// Whether [receiptId]'s basket could be sold to [holder]: throws what [sold] would, and writes nothing.
  void check(String workspaceId, String? holder, String receiptId, List<TillLine>? basket) => _withPasses(
    (c) => c.checkAtTill(workspaceId, holder, _units(receiptId, basket)),
  );

  /// The lines of a basket as the catalogue counts them, in whole units.
  static List<DemoTillUnits> _units(String receiptId, List<TillLine>? basket) => [
    for (final (i, l) in (basket ?? const <TillLine>[]).indexed)
      (lineId: '$receiptId-line-${i + 1}', itemId: l.itemId, units: _wholeUnits(l.quantity)),
  ];

  /// A correction's [made] lines: what the catalogue takes back of the passes their sale lines sold.
  void corrected(List<CounterBookLine> made) => _withPasses(
    (c) => c.correctedAtTill([
      for (final m in made)
        (lineId: m.correctsLineId!, itemId: '', units: _wholeUnits(m.quantity)),
    ]),
  );
}
