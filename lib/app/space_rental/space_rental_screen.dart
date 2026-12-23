// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the business rents out and what it rents, on one page. Of what it rents out:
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
import '../../core/privacy/recording_providers.dart';
import '../../core/state/settled_value.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/page_bar.dart';
import '../../core/ui/kit/records_in_section.dart';
import '../../core/ui/kit/records_table.dart';
import '../../core/ui/view_toggle.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/money/presentation/rental/rental_words.dart';
import '../../features/money/providers/space_rental_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../../l10n/app_localizations.dart';
import 'business_rental.dart';
import 'rate_card_access.dart';
import 'rate_card_task.dart';
import 'rentable_places.dart';
import 'rentals_to_come.dart';
import 'rented_from_others.dart';

/// The parts of the page: what the business rents out, and what it rents from others.
enum RentalPart {
  rentOut('rent'),
  fromOthers('tenant');

  const RentalPart(this.mode);

  /// The part's word in the page's address.
  final String mode;

  /// The page's address on this part.
  String get path => Uri(path: Routes.spaceRental, queryParameters: {_modeKey: mode}).toString();
}

const _modeKey = 'mode';

/// The part the address [uri] asks for: renting out, unless it names the other.
RentalPart rentalPartOf(Uri uri) => uri.queryParameters[_modeKey] == RentalPart.fromOthers.mode
    ? RentalPart.fromOthers
    : RentalPart.rentOut;

/// The page of rooms and rentals, one part at a time; whoever may see only one part gets that one and no choice.
class SpaceRentalScreen extends ConsumerWidget {
  const SpaceRentalScreen({this.part = RentalPart.rentOut, super.key});

  /// The part the address asks for.
  final RentalPart part;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final on = ref.watch(enabledFeaturesSyncProvider).contains;
    final held = ref.watch(myPermissionsProvider);
    final parts = [
      if (seesRentedOut(on, held)) RentalPart.rentOut,
      if (seesRentedFromOthers(on, held)) RentalPart.fromOthers,
    ];
    final shown = parts.contains(part) ? part : parts.firstOrNull;
    return Scaffold(
      appBar: pageBar(context, title: l10n.spaceRentalPageTitle),
      body: Padding(
        padding: AppSpacing.gutterAll,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (parts.length > 1) ...[
              ViewToggle<RentalPart>(
                key: const ValueKey('rental-switch'),
                options: [
                  ViewToggleOption(value: RentalPart.rentOut, icon: Icons.key_outlined, label: l10n.spaceRentalWeRentOut),
                  ViewToggleOption(value: RentalPart.fromOthers, icon: Icons.apartment_outlined, label: l10n.spaceRentalWeRent),
                ],
                selected: shown!,
                onChanged: (chosen) => context.go(chosen.path),
              ),
              const SizedBox(height: AppSpacing.md),
            ],
            Expanded(
              child: switch (shown) {
                RentalPart.rentOut => const _RentedOut(),
                RentalPart.fromOthers => const RentedFromOthers(),
                null => const SizedBox.shrink(),
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// What the business rents out: the way to rent a place out, the rentals to come, and the places with their prices. Whoever
/// prices only the rooms practitioners hire sees those rooms and nothing of the rest.
class _RentedOut extends ConsumerWidget {
  const _RentedOut();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null) return const SizedBox.shrink();
    final rentsPlaces = pricesPlaces(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider));
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.sm),
      child: Semantics(header: true, child: Text(text, style: Theme.of(context).textTheme.titleMedium)),
    );
    return ListView(
      children: [
        if (rentsPlaces) ...[
          BusinessRental(key: ValueKey(workspace.id), workspace: workspace),
          heading(l10n.spaceRentalToCome),
          RentalsToCome(workspaceId: workspace.id),
        ],
        heading(l10n.spaceRentalPlacesAndPrices),
        AsyncReadBody<List<RentablePlace>>.part(
          value: ref.watch(rentablePlacesProvider),
          onRetry: () => ref.invalidate(rentablePlacesProvider),
          retryKey: const ValueKey('space-rental-retry'),
          data: (places) => _RateCards(
            workspaceId: workspace.id,
            currency: workspace.currencyCode,
            places: rentsPlaces ? places : const [],
          ),
        ),
      ],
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
    final parking = ref.watch(parkingAreasProvider).value ?? const <String>{}; // empty-ok: a mark only
    String nameOf(RentablePlace p) => parking.contains(p.place.id)
        ? l10n.dotPair(_pathText(l10n, p), l10n.featureParkingTitle)
        : _pathText(l10n, p);
    return AsyncReadBody<List<PriceRuleLine>>.part(
      value: ref.watch(spaceRentalLinesProvider(workspaceId)),
      onRetry: () => ref.invalidate(spaceRentalLinesProvider(workspaceId)),
      data: (all) => AsyncReadBody<HiredRooms>.part(
        value: ref.watch(hiredRoomsProvider(workspaceId)).shownRead(filming: ref.watch(recordingPrivacyProvider)),
        onRetry: () => ref.invalidate(hiredRoomsProvider(workspaceId)),
        data: (hired) {
          String pricesOf(RentablePlace p) => _pricesText(l10n, money, p, all, fallbacks, hired.practitioners);
          void open(RentablePlace p) => unawaited(rateCardOf(p, all, fallbacks, hired.practitioners, workspaceId: workspaceId, currency: currency).open(context));
          final rows = [...places, ...hired.rooms];
          return RecordsInSection(rows: rows.length, maxRows: _shownRows, table: RecordsTable<RentablePlace>(
            tableId: 'space-rental',
            rows: rows,
            keyOf: (p) => p.place.id,
            searchText: nameOf,
            onOpen: open,
            empty: Text(l10n.spaceRentalFeesNone),
            cardBuilder: (context, p) => ListTile(
              key: ValueKey('space-rental-${p.place.id}'),
              contentPadding: EdgeInsets.zero,
              title: Text(nameOf(p)),
              subtitle: _PricesCell(pricesOf(p)),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => open(p),
            ),
            columns: [
              RecordColumn(
                id: 'place',
                label: l10n.spaceRentalPlaceColumn,
                flex: 4,
                hideable: false,
                cell: (_, p) =>
                    Text(nameOf(p), key: ValueKey('space-rental-${p.place.id}'), overflow: TextOverflow.ellipsis),
              ),
              RecordColumn(
                id: 'prices',
                label: l10n.spaceRentalPricesHint,
                flex: 6,
                cell: (_, p) => _PricesCell(pricesOf(p), overflow: TextOverflow.ellipsis),
              ),
            ],
          ));
        },
      ),
    );
  }
}

/// How many places show before the table scrolls its own rows.
const _shownRows = 12;

/// The prices of a place, or a dash where it has none, read out as the words that say so.
class _PricesCell extends StatelessWidget {
  const _PricesCell(this.prices, {this.overflow});

  final String prices;
  final TextOverflow? overflow;

  @override
  Widget build(BuildContext context) => prices.isEmpty
      ? Text('—', semanticsLabel: context.l10n.spaceRentalFeesNone)
      : Text(prices, overflow: overflow);
}

/// Where [p] is; a room of the studio says that it is one, since it may carry the name of the place it is.
String _pathText(AppLocalizations l10n, RentablePlace p) =>
    p.place.kind == RentalPlaceKind.sessionRoom ? l10n.labelWithValue(l10n.sessionRoomsTitle, p.path) : p.path;

/// The prices of [p] in one line: its own, those of each of [people] who has some, or whose it takes; empty for none.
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
  return parent != null && takesParents ? l10n.spaceRentalUsesParent(parent.name) : '';
}
