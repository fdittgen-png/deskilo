// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the rate cards of the business's places: every level, its offices, their tables and seats as a table,
// each with its lines (or the parent's it takes); a place opens its rate card as a task (a side panel at the desk, a
// sheet on a phone). The same lines are what a rental is charged by, and the Master data page counts them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/page_bar.dart';
import '../../core/ui/kit/records_table.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/presentation/rental/rental_words.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/plan/providers/floor_plan_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import 'business_rental.dart';
import 'rate_card_task.dart';

/// A place that may be rented out: the place, its name, where it sits, and the place it may take its prices from.
/// The query of the page's address that opens it on renting out rather than on its prices (#4994).
const _modeKey = 'mode';
const _rentMode = 'rent';

/// The page's address on renting out.
final String spaceRentalRentPath = Uri(path: Routes.spaceRental, queryParameters: {_modeKey: _rentMode}).toString();

/// Whether [uri] opens the page on renting out.
bool spaceRentalRentsOut(Uri uri) => uri.queryParameters[_modeKey] == _rentMode;

typedef RentablePlace = ({RentalPlace place, String name, String path, ({RentalPlace place, String name})? parent});

/// Every level of the business, its offices, their tables and their seats, in the plan's order.
final _rentablePlacesProvider = FutureProvider.autoDispose<List<RentablePlace>>((ref) async {
  final levels = await ref.watch(levelsProvider.future);
  final out = <RentablePlace>[];
  for (final level in levels) {
    final plan = await ref.watch(floorPlanProvider(level.id).future);
    final levelPlace = (kind: RentalPlaceKind.level, id: level.id);
    out.add((place: levelPlace, name: level.name, path: level.name, parent: null));
    for (final office in plan.offices) {
      final officePlace = (kind: RentalPlaceKind.office, id: office.id);
      final officePath = '${level.name} › ${office.name}';
      out.add((place: officePlace, name: office.name, path: officePath, parent: (place: levelPlace, name: level.name)));
      for (final desk in plan.desksOf(office.id)) {
        final deskPlace = (kind: RentalPlaceKind.desk, id: desk.id);
        final deskPath = '$officePath › ${desk.name}';
        out.add((place: deskPlace, name: desk.name, path: deskPath, parent: (place: officePlace, name: office.name)));
        for (final seat in plan.seatsOf(desk.id)) {
          out.add((
            place: (kind: RentalPlaceKind.seat, id: seat.id),
            name: seat.name,
            path: '$deskPath › ${seat.name}',
            parent: (place: deskPlace, name: desk.name),
          ));
        }
      }
    }
  }
  return out;
});

class SpaceRentalScreen extends ConsumerWidget {
  const SpaceRentalScreen({this.rent = false, super.key});

  final bool rent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final places = ref.watch(_rentablePlacesProvider);
    final lines = workspace == null ? null : ref.watch(spaceRentalLinesProvider(workspace.id));
    final fallbacks = workspace == null
        ? const <String>{}
        : ref.watch(spaceRentalFallbacksProvider(workspace.id)).value ?? const <String>{}; // empty-ok: none set yet
    final money = appFormatOf(context).moneyIn(workspace?.currencyCode);
    String pricesOf(RentablePlace p, List<PriceRuleLine> all) {
      final own = [
        for (final l in all)
          if (l.place.id == p.place.id) priceLineText(l10n, money, l),
      ];
      if (own.isNotEmpty) return own.join(' · ');
      if (p.parent case final parent? when fallbacks.contains(p.place.id)) return l10n.spaceRentalUsesParent(parent.name);
      return l10n.spaceRentalFeesNone;
    }

    void open(RentablePlace p, List<PriceRuleLine> all) {
      if (workspace == null) return;
      unawaited(
        RateCardTask(
          workspaceId: workspace.id,
          currency: workspace.currencyCode,
          place: p,
          lines: [
            for (final l in all)
              if (l.place.id == p.place.id) l,
          ],
          fallback: fallbacks.contains(p.place.id),
        ).open(context),
      );
    }

    return Scaffold(
      appBar: pageBar(
        context,
        title: rent ? l10n.featureSpaceRentalTitle : l10n.spaceRentalFeesTitle,
        actions: [
          pageBarAction(
            key: const ValueKey('rental-switch'),
            label: rent ? l10n.spaceRentalFeesTitle : l10n.spaceRentalRentOut,
            onPressed: () => context.go(rent ? Routes.spaceRental : spaceRentalRentPath),
          ),
        ],
      ),
      body: Padding(
        padding: AppSpacing.gutterAll,
        child: AsyncReadBody<List<RentablePlace>>(
          value: places,
          onRetry: () => ref.invalidate(_rentablePlacesProvider),
          retryKey: const ValueKey('space-rental-retry'),
          data: (rows) => rent ? BusinessRental(key: ValueKey(workspace?.id), places: rows) : AsyncReadBody<List<PriceRuleLine>>(
            value: lines ?? const AsyncValue.data([]),
            onRetry: () => workspace == null ? null : ref.invalidate(spaceRentalLinesProvider(workspace.id)),
            data: (all) => RecordsTable<RentablePlace>(
              tableId: 'space-rental',
              rows: rows,
              keyOf: (p) => p.place.id,
              searchText: (p) => p.path,
              onOpen: (p) => open(p, all),
              empty: Text(l10n.spaceRentalFeesNone),
              cardBuilder: (context, p) => ListTile(
                key: ValueKey('space-rental-${p.place.id}'),
                contentPadding: EdgeInsets.zero,
                title: Text(p.path),
                subtitle: Text(pricesOf(p, all)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => open(p, all),
              ),
              columns: [
                RecordColumn(
                  id: 'place',
                  label: l10n.spaceRentalFeesTitle,
                  flex: 4,
                  hideable: false,
                  cell: (_, p) =>
                      Text(p.path, key: ValueKey('space-rental-${p.place.id}'), overflow: TextOverflow.ellipsis),
                ),
                RecordColumn(
                  id: 'prices',
                  label: l10n.spaceRentalPricesHint,
                  flex: 6,
                  cell: (_, p) => Text(pricesOf(p, all), overflow: TextOverflow.ellipsis),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
