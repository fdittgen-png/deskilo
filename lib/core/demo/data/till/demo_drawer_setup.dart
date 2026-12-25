// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367, #4614, #4668 -- what the Demo drawer reads from the app when an act needs it: the business currency, the
// German TSE that signs cash moved in and out (and what it signed), the business's drawer settings, who may see the
// finances or pay out above the limit, the signed-in member, and the places a till may sell from.
import '../../demo_names.dart';
import '../demo_stock_ids.dart';
import '../demo_tse_signer.dart';
import 'demo_second_person.dart';
import 'demo_till_domain.dart';

class DemoDrawerSetup {
  DemoDrawerSetup(this.currency);

  /// #4511 -- the business currency, whose notes and coins the tills count in.
  final String currency;

  /// #4614 -- the TSE of a German business: cash paid in or out is signed first, as a transfer; null elsewhere.
  DemoTseSigner? tse;

  /// #4819 -- the Demo's day, which the cash a TSE signs is stamped with; null keeps the till tests' fixed day.
  DateTime Function()? clock;

  /// #4614 -- what the TSE signed for each entry, by its id.
  final Map<String, Map<String, Object?>> signedEntries = {};

  /// The business's settings, read when an act needs them; the registry defaults until the app wires the real ones.
  DrawerSettings Function() rules = () => const DrawerSettings(
    blindCount: true,
    byDenomination: false,
    paidOutLimitMinor: 0,
  );

  /// The second person this business's till and drawer ask.
  final second = DemoSecondPerson();

  /// Whether the signed-in person may see the finances (and so the expected cash of a blind count).
  bool Function() canSeeFinances = () => false;

  /// Whether the signed-in person may record outgoing payments (a paid-out above the limit).
  bool Function() canRecordOutgoing = () => false;

  /// The signed-in member.
  String Function() me = () => 'demo-member';

  /// The places a till may be given: those of the Demo's main store that hold stock (demo_stock_config_commands.dart).
  /// #4819 -- named in the language the Demo was entered in.
  TillSellingPlaces Function() places = () => TillSellingPlaces(
    defaultCode: 'MAIN',
    places: [
      TillSellingPlace(
        id: DemoStockPlace.main,
        code: 'MAIN',
        name: DemoNames.of(DemoName.mainStore),
        path: ['MAIN'],
      ),
      TillSellingPlace(
        id: DemoStockPlace.sales,
        code: 'SALES',
        name: DemoNames.of(DemoName.salesFloor),
        path: ['MAIN', 'SALES'],
      ),
      TillSellingPlace(
        id: DemoStockPlace.shelf,
        code: 'SHELF-A',
        name: DemoNames.of(DemoName.shelfA),
        path: ['MAIN', 'SHELF-A'],
      ),
    ],
  );
}
