// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690, #4720 -- the places' rate cards (price_rule_lines and price_rule_fallbacks, read under their policies), the
// one quote (price_rule_quote) and the commands (set_price_rule_lines_v1, set_price_rule_fallback_v1,
// space_rental_book_v2). A refusal reaches the command as the server's code.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/data/paged_fetch.dart';
import '../domain/space_rental.dart';

/// The place a row names in its one set column of [kinds].
RentalPlace? _placeOf(JsonReader r, Iterable<RentalPlaceKind> kinds) {
  for (final kind in kinds) {
    if (r.stringOrNull('${kind.wire}_id') case final id?) return (kind: kind, id: id);
  }
  return null;
}

/// The kind of place [wire] names; null for one this app does not know.
RentalPlaceKind? _kindOf(String? wire) {
  for (final k in RentalPlaceKind.values) {
    if (k.wire == wire) return k;
  }
  return null;
}

class SupabaseSpaceRentalRepository 
    implements SpaceRentalRepository, SiteRentalRepository, RentalSeriesRepository {
  const SupabaseSpaceRentalRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<PriceRuleLine>> lines(String workspaceId) async {
    final rows = await fetchConfigurationList(
      table: 'price_rule_lines',
      build: () => _client
          .from('price_rule_lines')
          .select()
          .eq('workspace_id', workspaceId)
          .eq('active', true)
          .isFilter('product_id', null),
    );
    return [
      for (final row in rows)
        if (JsonReader.of(row, context: 'price rule line') case final r)
          if ((_placeOf(r, RentalPlaceKind.values), PriceUnit.of(r.string('unit'))) case (final place?, final unit?))
            PriceRuleLine(
              id: r.string('id'),
              place: place,
              practitionerId: r.stringOrNull('practitioner_id'),
              unit: unit,
              fromUnits: r.integer('from_units'),
              toUnits: r.intOrNull('to_units'),
              mode: PriceLineMode.of(r.stringOrNull('mode')),
              priceMinor: r.integer('price_minor'),
            ),
    ];
  }

  @override
  Future<Set<String>> fallbacks(String workspaceId) async {
    final rows = await fetchConfigurationList(
      table: 'price_rule_fallbacks',
      build: () =>
          _client.from('price_rule_fallbacks').select('office_id, desk_id, seat_id').eq('workspace_id', workspaceId),
    );
    return {
      for (final row in rows)
        if (_placeOf(JsonReader.of(row, context: 'price rule fallback'), RentalPlaceKind.values) case final place?)
          place.id,
    };
  }

  @override
  Future<void> setLines(
    String workspaceId,
    RentalPlace place,
    List<PriceRuleLine> lines, {
    String? practitionerId,
  }) => _client.rpc<void>(
    'set_price_rule_lines_v1',
    params: {
      'p_workspace_id': workspaceId,
      'p_kind': place.kind.wire,
      'p_id': place.id,
      'p_lines': [
        for (final l in lines)
          {
            'unit': l.unit.wire,
            'from_units': l.fromUnits,
            'to_units': l.toUnits,
            'mode': l.mode.wire,
            'price_minor': l.priceMinor,
          },
      ],
      // left out for everyone, so a server without it still prices a place
      'p_practitioner_id': ?practitionerId,
    },
  );

  @override
  Future<void> setFallback(String workspaceId, RentalPlace place, {required bool on}) => _client.rpc<void>(
    'set_price_rule_fallback_v1',
    params: {'p_workspace_id': workspaceId, 'p_kind': place.kind.wire, 'p_id': place.id, 'p_on': on},
  );

  @override
  Future<RentalQuote?> quote(
    String workspaceId,
    RentalPlace place,
    DateTime from,
    DateTime to, {
    PriceUnit? unit,
  }) async {
    final answer = await _client.rpc<Object?>(
      'price_rule_quote',
      params: {
        'p_workspace_id': workspaceId,
        'p_kind': place.kind.wire,
        'p_id': place.id,
        'p_from': from.toUtc().toIso8601String(),
        'p_to': to.toUtc().toIso8601String(),
        'p_unit': unit?.wire,
      },
    );
    if (answer == null) return null;
    final r = JsonReader.of(answer, context: 'rental quote');
    final quoted = PriceUnit.of(r.string('unit'));
    final owner = _kindOf(r.stringOrNull('owner_kind'));
    // a unit or a kind of place this app does not know: no quote it could show
    if (quoted == null || owner == null) return null;
    return RentalQuote(
      lineId: r.string('line_id'),
      owner: (kind: owner, id: r.string('owner_id')),
      unit: quoted,
      mode: PriceLineMode.of(r.stringOrNull('mode')),
      units: r.integer('units'),
      unitPriceMinor: r.integer('unit_price_minor'),
      amountMinor: r.integer('amount_minor'),
    );
  }

  @override
  Future<SpaceRented> rent(String workspaceId, SpaceRentalAsk ask) async {
    final answer = await _client.rpc<Object?>(
      'space_rental_book_v2',
      params: {
        'p_workspace_id': workspaceId,
        'p_request_id': ask.requestId,
        'p_customer_id': ask.customerId,
        'p_kind': ask.place.kind.wire,
        'p_place_id': ask.place.id,
        'p_starts_at': ask.startsAt.toUtc().toIso8601String(),
        'p_unit': ask.unit?.wire,
        'p_units': ask.units,
        'p_ends_at': ask.endsAt?.toUtc().toIso8601String(),
      },
    );
    final r = JsonReader.of(answer, context: 'space rental');
    return (
      reservationId: r.string('reservation_id'),
      endsAt: r.dateTime('ends_at'),
      amountCents: r.integer('amount_cents'),
    );
  }

  /// What both calls of a series are asked with.
  Map<String, Object?> _seriesParams(RentalSeriesAsk ask) => {
    'p_workspace_id': ask.workspaceId,
    'p_kind': ask.place.kind.wire,
    'p_place_id': ask.place.id,
    'p_starts_at': ask.startsAt.toUtc().toIso8601String(),
    'p_unit': ask.unit?.wire,
    'p_units': ask.units,
    'p_ends_at': ask.endsAt?.toUtc().toIso8601String(),
    'p_pattern': ask.repeat.name,
    // a day of the calendar, not an instant
    'p_until': ask.until.toIso8601String().substring(0, 10),
  };

  @override
  Future<RentalSeriesDates> seriesDates(RentalSeriesAsk ask) async {
    final answer = await _client.rpc<Object?>('space_rental_series_preview_v1', params: _seriesParams(ask));
    return RentalSeriesDates([
      for (final row in JsonReader.of(answer, context: 'rental series dates').requiredList('dates'))
        if (JsonReader.of(row, context: 'rental series date') case final r)
          (
            day: DateTime.parse(r.string('day')),
            taken: r.isTrue('taken'),
            amountMinor: r.intOrNull('amount_minor'),
            vatPercent: r.number('vat_percent'),
          ),
    ]);
  }

  @override
  Future<RentalSeriesBooked> rentSeries(
    RentalSeriesAsk ask, {
    required String requestId,
    required String customerId,
  }) async {
    final answer = await _client.rpc<Object?>(
      'space_rental_book_series_v1',
      params: {..._seriesParams(ask), 'p_request_id': requestId, 'p_customer_id': customerId},
    );
    final r = JsonReader.of(answer, context: 'rental series');
    final reservations = [
      for (final row in r.requiredList('reservations'))
        if (JsonReader.of(row, context: 'rental series booking') case final b)
          (reservationId: b.string('reservation_id'), startsAt: b.dateTime('starts_at')),
    ];
    return (
      booked: reservations.length,
      reservations: reservations,
      taken: [for (final day in r.requiredList('taken')) DateTime.parse('$day')],
      amountCents: r.integer('amount_cents'),
    );
  }

  @override
  Future<List<String>> rentSite(SiteRental ask) async {
    final answer = await _client.rpc<Object?>('site_rental_book_v1', params: {
      'p_workspace_id': ask.workspaceId,
      'p_request_id': ask.requestId,
      'p_customer_id': ask.customerId,
      'p_site_id': ask.siteId,
      'p_starts_at': ask.from.toUtc().toIso8601String(),
      'p_ends_at': ask.to.toUtc().toIso8601String(),
      'p_levels': ask.prices,
    });
    return [for (final id in JsonReader.of(answer, context: 'site rental').requiredList('reservations')) '$id'];
  }
}
