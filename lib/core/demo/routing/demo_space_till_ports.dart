// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 — each space's till: its own counter, its own numbers (#4185: the reference business opens its book with a cash
// sale and a sale whose card answer was lost). The till's ports: its sales, its drawer (following the business's
// settings and the person's rights) and its offline sales. #4718: its own unit.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../settings/settings.dart' show SettingScope, SettingVersion;
import '../data/demo_till.dart';
import '../data/demo_till_drawer.dart';
import '../data/demo_till_saturday.dart' show seedDemoSaturday;
import '../data/demo_tse_connection.dart';
import '../data/demo_tse_counter.dart';
import '../data/demo_tse_signer.dart';
import '../data/till/demo_till_commissioning.dart';
import '../demo_fixture.dart';
import '../demo_space_pick.dart';
import 'demo_routing_features.dart';
import 'demo_space_routing_rules.dart';
import 'demo_space_stock_kit.dart' show DemoStocks;

/// #5230 -- the setting that holds a business's declaration of a fiscal register obligation.
const _fiscalObligationKey = 'counter.fiscal_obligation';

/// #5230 -- each Demo business declares the case its till runs under, no fiscal register obligation, as its own
/// setting value: the settings editor and the readiness read this one value (the registry default stays the cautious
/// one, `register_required`).
final List<SettingVersion> demoTillDeclarationSeed = [
  for (final key in DemoSpaceKey.values)
    SettingVersion(
      scope: SettingScope.workspace,
      workspaceId: key.id,
      key: _fiscalObligationKey,
      value: 'none',
      validFrom: 'v1',
    ),
];

/// The till ports of the space being looked at.
List<Override> demoTillOverrides(DemoSpaces<DemoTill> tills, DemoStocks stocks) => [
  // #4811 -- a sale's goods leave the business's own stock ledger (the till checks the ledger is its business's)
  tillPortProvider.overrideWith((ref) {
    final ledger = stocks.of(ref).ledger;
    final settings = ref.read(settingsSourceProvider);
    return demoPickSpace<DemoTill>(ref, tills)
      ..goods = (() => ledger)
      // #5230 -- the readiness reads the declaration the business's settings hold, as the server does
      ..declaration = ((ws) async {
        final set = await settings.load(ws);
        return '${set.effective[_fiscalObligationKey] ?? 'register_required'}';
      });
  }),
  counterBookPortProvider.overrideWith((ref) => demoPickSpace(ref, tills)),
  // #4367 — the drawer follows the business's settings and the person's rights, as the server does.
  tillDrawerPortProvider.overrideWith((ref) {
    // the till's own drawer: the till seeds it (#4367)
    return demoPickSpace<DemoTill>(ref, tills).drawer!
      ..rules = (() {
        final settings = ref.read(currentSettingsProvider).asData?.value;
        return settings == null
            ? demoUnsetDrawerSettings
            : demoDrawerSettingsOf(settings);
      })
      ..canSeeFinances = (() => ref
          .read(myPermissionsProvider)
          .contains(WorkspacePermission.viewFinances))
      ..canRecordOutgoing = (() => ref
          .read(myPermissionsProvider)
          .contains(WorkspacePermission.recordOutgoingPayments))
      ..me = (() => ref.read(myMemberProvider).value?.id ?? 'demo-member');
  }),
  tillOfflinePortProvider.overrideWith((ref) => demoPickSpace(ref, tills)),
  // #4369 -- the German TSE, kept in memory
  tseConnectionPortProvider.overrideWithValue(DemoTseConnection()),
  dsfinvkPortProvider.overrideWithValue(DemoDsfinvk()), // #4370
  // #4932 -- the owner's commissioning acts, kept in memory
  tillCommissioningPortProvider.overrideWithValue(DemoTillCommissioning()),
];

/// Each space's till over its own drawer, seeded as its business opens its book.
DemoSpaces<DemoTill> demoTills(
  DemoFixture fixture,
  DemoSpaces<DemoTillDrawer> drawers,
) => demoSpacesOf((key) {
  final country = fixture.workspaces.workspaces
      .firstWhere((w) => w.id == key.id)
      .countryCode;
  // #4369, #4614 -- one TSE for the till and its drawer
  final signer = drawers.at(key).tse = demoTseSignerFor(country);
  drawers.at(key).clock = () => fixture.seededAt; // #4819 signed cash on the Demo's day
  final till = DemoTill(
    drawer: drawers.at(key),
    country: country,
    currency: key.currency,
    vatPercent: 20,
    // #4436 -- a sale is kept with the Demo's day, so the trace finds it from its track IDs
    clock: () => fixture.seededAt,
    tse: signer,
    // #4718 P4 -- the passes a sale writes
    passes: () => fixture.space(key).money.useCatalogue,
    // #4819 -- food at the business's own reduced rate
    reducedRates: () => [
      for (final r in fixture.space(key).money.vatRates)
        if (r.groupKey == 'reduced' && r.percent > 0) r.percent,
    ],
  );
  return switch (key) {
    DemoSpaceKey.home => seedDemoSaturday(
      till
        ..seed()
        ..seedGiftBaskets(),
    ), // #4367, #4372
    DemoSpaceKey.leipzig => seedDemoTseCounter(
      till,
    ), // #4369 -- a sale signed, one during an outage
    _ => till,
  };
});
