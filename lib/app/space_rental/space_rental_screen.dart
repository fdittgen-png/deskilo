// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the rate cards of the business's places: every level, its offices, their tables and seats, and the
// rooms practitioners hire, as a table, each with its lines (or the parent's it takes); a place opens its rate card as a task (a side panel at the desk, a
// sheet on a phone). The same lines are what a rental is charged by, and the Master data page counts them.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/format_controller.dart';
import '../../core/i18n/money_format.dart';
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
import '../../features/sessions/providers/session_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import 'business_rental.dart';
import 'rate_card_access.dart';
import 'rate_card_task.dart';

/// The query of the page's address that opens it on renting out rather than on its prices (#4994).
const _modeKey = 'mode';
const _rentMode = 'rent';

/// The page's address on renting out.
final String _rentPath = Uri(path: Routes.spaceRental, queryParameters: {_modeKey: _rentMode}).toString();

/// Whether [uri] opens the page on renting out.
bool spaceRentalRentsOut(Uri uri) => uri.queryParameters[_modeKey] == _rentMode;

/// What a rate card is for: the place, its name, where it sits, and the place it may take its prices from.
typedef RentablePlace = ({RentalPlace place, String name, String path, ({RentalPlace place, String name})? parent});

/// The rooms practitioners hire, and the practitioners who may have a price of their own.
typedef _HiredRooms = ({List<RentablePlace> rooms, List<({String id, String name})> practitioners});

const _HiredRooms _noRooms = (rooms: [], practitioners: []);

/// The studio's rooms in use, for whoever prices them (the server asks the same: the services and the finances); none while
/// rooms are not hired out.
final _hiredRoomsProvider = FutureProvider.autoDispose.family<_HiredRooms, String>((ref, workspaceId) async {
  if (!pricesHiredRooms(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider))) return _noRooms;
  final rooms = await ref.watch(sessionRoomsProvider(workspaceId).future);
  final practitioners = await ref.watch(sessionPractitionersProvider(workspaceId).future);
  final places = {for (final p in await ref.watch(_rentablePlacesProvider.future)) p.place.id: p};
  return (
    rooms: [
      for (final r in rooms)
        if (!r.retired)
          (
            place: (kind: RentalPlaceKind.sessionRoom, id: r.id),
            name: r.name,
            path: r.name,
            parent: switch (places[r.place?.id]) {
              final at? => (place: at.place, name: at.path),
              null => null,
            },
          ),
    ],
    practitioners: [
      for (final p in practitioners)
        if (!p.retired) (id: p.id, name: p.displayName),
    ],
  );
});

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

/// The page of the rate cards, or of renting a place out.
class SpaceRentalScreen extends ConsumerWidget {
  const SpaceRentalScreen({this.rent = false, super.key});

  /// Whether the address asks for renting out rather than the prices.
  final bool rent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    // whoever prices only the rooms practitioners hire sees neither the places nor renting them out
    final rentsPlaces = pricesPlaces(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider));
    final rent = this.rent && rentsPlaces;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return Scaffold(
      appBar: pageBar(
        context,
        title: rent ? l10n.featureSpaceRentalTitle : l10n.spaceRentalFeesTitle,
        actions: [
          if (rentsPlaces)
            pageBarAction(
              key: const ValueKey('rental-switch'),
              label: rent ? l10n.spaceRentalFeesTitle : l10n.spaceRentalRentOut,
              onPressed: () => context.go(rent ? Routes.spaceRental : _rentPath),
            ),
        ],
      ),
      body: Padding(
        padding: AppSpacing.gutterAll,
        child: AsyncReadBody<List<RentablePlace>>(
          value: ref.watch(_rentablePlacesProvider),
          onRetry: () => ref.invalidate(_rentablePlacesProvider),
          retryKey: const ValueKey('space-rental-retry'),
          data: (places) => rent
              ? BusinessRental(key: ValueKey(workspace?.id), places: places)
              : workspace == null
              ? const SizedBox.shrink()
              : _RateCards(workspaceId: workspace.id, currency: workspace.currencyCode, places: rentsPlaces ? places : const []),
        ),
      ),
    );
  }
}

/// The rate cards of [places] and of the rooms practitioners hire, as a table; a row opens its card.
class _RateCards extends ConsumerWidget {
  const _RateCards({required this.workspaceId, required this.currency, required this.places});

  final String workspaceId;
  final String currency;
  final List<RentablePlace> places;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final money = appFormatOf(context).moneyIn(currency);
    final fallbacks = ref.watch(spaceRentalFallbacksProvider(workspaceId)).value ?? const <String>{}; // empty-ok: none set yet
    return AsyncReadBody<List<PriceRuleLine>>(
      value: ref.watch(spaceRentalLinesProvider(workspaceId)),
      onRetry: () => ref.invalidate(spaceRentalLinesProvider(workspaceId)),
      data: (all) => AsyncReadBody<_HiredRooms>(
        value: ref.watch(_hiredRoomsProvider(workspaceId)),
        onRetry: () => ref.invalidate(_hiredRoomsProvider(workspaceId)),
        data: (hired) {
          String pricesOf(RentablePlace p) => _pricesText(l10n, money, p, all, fallbacks, hired.practitioners);
          void open(RentablePlace p) => unawaited(_card(p, all, fallbacks, hired.practitioners).open(context));
          return RecordsTable<RentablePlace>(
            tableId: 'space-rental',
            rows: [...places, ...hired.rooms],
            keyOf: (p) => p.place.id,
            searchText: (p) => _pathText(l10n, p),
            onOpen: open,
            empty: Text(l10n.spaceRentalFeesNone),
            cardBuilder: (context, p) => ListTile(
              key: ValueKey('space-rental-${p.place.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(_pathText(l10n, p)),
              subtitle: Text(pricesOf(p)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(p),
            ),
            columns: [
              RecordColumn(
                id: 'place',
                label: l10n.spaceRentalFeesTitle,
                flex: 4,
                hideable: false,
                cell: (_, p) =>
                    Text(_pathText(l10n, p), key: ValueKey('space-rental-${p.place.id}'), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'prices',
                label: l10n.spaceRentalPricesHint,
                flex: 6,
                cell: (_, p) => Text(pricesOf(p), overflow: TextOverflow.ellipsis),
              ),
            ],
          );
        },
      ),
    );
  }

  /// The task that edits the card of [p].
  RateCardTask _card(RentablePlace p, List<PriceRuleLine> all, Set<String> fallbacks, List<({String id, String name})> people) =>
      RateCardTask(
        workspaceId: workspaceId,
        currency: currency,
        place: p,
        lines: [
          for (final l in all)
            if (l.place.id == p.place.id) l,
        ],
        fallback: fallbacks.contains(p.place.id),
        practitioners: p.place.kind == RentalPlaceKind.sessionRoom ? people : const [],
      );
}

/// Where [p] is; a room of the studio says that it is one, since it may carry the name of the place it is.
String _pathText(AppLocalizations l10n, RentablePlace p) =>
    p.place.kind == RentalPlaceKind.sessionRoom ? l10n.labelWithValue(l10n.sessionRoomsTitle, p.path) : p.path;

/// The prices of [p] in one line: its own, those of each of [people] who has some, or whose it takes.
String _pricesText(
  AppLocalizations l10n,
  MoneyFormat money,
  RentablePlace p,
  List<PriceRuleLine> all,
  Set<String> fallbacks,
  List<({String id, String name})> people,
) {
  String of(String? practitionerId) => [
    for (final l in all)
      if (l.place.id == p.place.id && l.practitionerId == practitionerId) priceLineText(l10n, money, l),
  ].join(' · ');
  final own = [
    of(null),
    for (final who in people)
      if (of(who.id) case final theirs when theirs.isNotEmpty) l10n.labelWithValue(who.name, theirs),
  ].where((text) => text.isNotEmpty);
  if (own.isNotEmpty) return own.join(' · ');
  final takesParents = !p.place.kind.hasParent || fallbacks.contains(p.place.id);
  final parent = p.parent;
  return parent != null && takesParents ? l10n.spaceRentalUsesParent(parent.name) : l10n.spaceRentalFeesNone;
}
