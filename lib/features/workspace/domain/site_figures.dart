// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The figures of the sites side by side: what each site brought in, cost and was used in whole months, and what no site is
// named for. A figure this person may not read is not in the answer at all.
import 'bi_query.dart' show BiGrain, BiPeriod;
import 'workspace_feature.dart';
import 'workspace_permission.dart';

/// One figure of the sites, in the order the page shows them.
enum SiteFigure {
  bookings('bookings'),
  rentals('rentals'),
  classes('classes'),
  costs('costs'),
  hours('hours', isMoney: false),

  /// The hours of the rooms without a seat. It comes with [hours], and only where there are such rooms.
  roomHours('room_hours', isMoney: false),
  goods('goods');

  const SiteFigure(this.wire, {this.isMoney = true});

  /// What the server calls it.
  final String wire;

  /// Whether it is an amount in a currency; the others are seconds.
  final bool isMoney;

  /// The figure the server calls [wire]; null for one this app does not know yet.
  static SiteFigure? of(String wire) => values.where((f) => f.wire == wire).firstOrNull;
}

/// One figure in one currency: minor units, or seconds without a currency. [total] is the figure of the whole business.
typedef SiteFigurePart = ({String? currency, num total, num notPlaced, Map<String, num> sites});

/// One figure with a part for each currency; [partly] when something in it has no amount.
typedef SiteFigureRead = ({bool partly, List<SiteFigurePart> parts});

/// A site with a column of figures; [gone] for one that was deleted, under the name it had.
typedef FiguredSite = ({String id, String name, bool gone});

/// What the server answers for the months from [fromMonth] to [toMonth].
class SiteFigures {
  const SiteFigures({
    required this.fromMonth,
    required this.toMonth,
    required this.sites,
    required this.figures,
    this.takenOverOn,
    this.notOver = false,
  });

  final String fromMonth;
  final String toMonth;

  /// The sites of the business, the default one first and the deleted ones last.
  final List<FiguredSite> sites;

  /// The figures open to this person; one that is not open is absent.
  final Map<SiteFigure, SiteFigureRead> figures;

  /// The day since when the moves of the floors are kept, when the months begin before it.
  final DateTime? takenOverOn;

  /// Whether the last month still runs.
  final bool notOver;

  /// Whether nothing was brought in, spent or used in the months. The goods are those of today and say nothing of them.
  bool get isEmpty => figures.entries.every(
    (f) =>
        f.key == SiteFigure.goods ||
        !f.value.partly && f.value.parts.every((p) => p.total == 0 && p.notPlaced == 0 && p.sites.values.every((v) => v == 0)),
  );

  /// Whether something of [figure] stands at no site.
  bool hasNotPlaced(SiteFigure figure) => figures[figure]?.parts.any((p) => p.notPlaced.round() != 0) ?? false;
}

/// Where the figures of the sites come from.
abstract interface class SiteFiguresRepository {
  /// The figures of the business [workspaceId] for the months of [period].
  Future<SiteFigures> read(String workspaceId, BiPeriod period);
}

/// The first and the last month of [period], as the server takes them.
({String from, String to}) monthsOf(BiPeriod period) {
  assert(period.grain != BiGrain.week, 'the figures of the sites are of whole months');
  String month(int number) => '${period.year}-${number.toString().padLeft(2, '0')}';
  return (from: month(period.startMonth), to: month(period.startMonth + period.grain.months - 1));
}

/// What each figure asks for: the functions that are on, and one right out of each group.
const _asks = <SiteFigure, (Set<WorkspaceFeature>, List<Set<WorkspacePermission>>)>{
  SiteFigure.bookings: (
    {WorkspaceFeature.workspaceStatus},
    [{WorkspacePermission.viewAnalytics}, {WorkspacePermission.viewFinances}],
  ),
  SiteFigure.rentals: (
    {WorkspaceFeature.spaceRental, WorkspaceFeature.moneyTab},
    [{WorkspacePermission.manageBilling}],
  ),
  SiteFigure.classes: (
    {WorkspaceFeature.workspaceOverview, WorkspaceFeature.sessions},
    [{WorkspacePermission.viewAnalytics}, {WorkspacePermission.viewFinances}],
  ),
  SiteFigure.costs: (
    {WorkspaceFeature.purchaseAnalytics},
    [{WorkspacePermission.viewAnalytics}, {WorkspacePermission.viewFinances}],
  ),
  SiteFigure.hours: ({WorkspaceFeature.capacityKpi}, [{WorkspacePermission.viewAnalytics}]),
  SiteFigure.goods: (
    {WorkspaceFeature.stockManagement},
    [
      {WorkspacePermission.viewStock, WorkspacePermission.manageStock},
      {WorkspacePermission.viewFinances, WorkspacePermission.managePurchases},
    ],
  ),
};

/// The figures of the sites open to whoever holds [permissions] while [features] are on, as the server decides it. None
/// without the function of several sites.
Set<SiteFigure> openSiteFigures(Set<WorkspaceFeature> features, Set<WorkspacePermission> permissions) => {
  if (features.contains(WorkspaceFeature.multiSite))
    for (final MapEntry(key: figure, value: (functions, rights)) in _asks.entries)
      if (features.containsAll(functions) && rights.every((any) => any.any(permissions.contains))) figure,
};
