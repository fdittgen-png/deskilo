// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The files of a Demo session and the stores behind them. They belong to the session's fixture, as the goods do: what a
// visitor brought stands whoever they look as.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../time/clock.dart';
import '../data/demo_take_on_domain.dart';
import '../data/demo_take_on_records.dart';
import '../demo_fixture.dart';
import '../demo_space_pick.dart';
import '../seed/demo_take_on_seed.dart';
import 'demo_space_stock_kit.dart';

/// The files one Demo session brought, and the examples it offers.
class DemoTakeOns {
  DemoTakeOns._(this._fixture, DateTime Function() now) {
    files = InMemoryTakeOnRepository(records: _records, now: now);
    standDemoPracticeFile(files, DemoSpaceKey.practice.id, _fixture.seededAt);
  }

  /// The files of [fixture] as [ref]'s container looks at them.
  factory DemoTakeOns.of(Ref ref, DemoFixture fixture) {
    final session = _byFixture[fixture] ??= DemoTakeOns._(fixture, ref.read(clockProvider).now);
    final key = demoOpenSpace(ref);
    // only these two keep stock; asked for another business the kits answer with the first one's
    if (key == DemoSpaceKey.home || key == DemoSpaceKey.shop) session._goods[key.id] = DemoStocks.on(fixture).of(ref);
    return session;
  }

  /// Kept beside the fixture and not in it: the fixture knows no routing.
  static final _byFixture = Expando<DemoTakeOns>('demo files');

  final DemoFixture _fixture;
  final Map<String, DemoStock> _goods = {};
  late final _records = DemoTakeOnRecords(_storesOf);

  /// The files of every business of the session.
  late final InMemoryTakeOnRepository files;

  /// The lines of the example of [kind] for [workspaceId] in [language].
  Future<List<Map<String, String>>> example(String workspaceId, TakeOnKind kind, String language) async =>
      demoTakeOnExample(kind, language, items: _records.broughtItems(workspaceId));

  DemoTakeOnStores _storesOf(String workspaceId) {
    final key = DemoSpaceKey.of(workspaceId);
    final stores = _fixture.stores.at(key);
    final goods = _goods[workspaceId];
    return (
      customers: stores.billingCustomers,
      suppliers: stores.buying.suppliers,
      vatRates: _fixture.space(key).money.vatRates,
      goods: goods == null
          ? null
          : (config: goods.config, ledger: goods.ledger, operations: goods.operations, seeded: goods.seeded),
    );
  }
}
