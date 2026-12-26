// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An item of the catalogue is saved value by value: what the form showed and what it holds now, for the values that
// differ alone. The server refuses the save when one of them is no longer what was shown, so two people who change the
// same item do not undo each other.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import '../../../core/failure/app_failure.dart';
import '../../../core/failure/item_column.dart';
import '../../../core/failure/moved_value.dart';
import 'item_promotion_row.dart';
import 'service_item.dart';

/// The values of an item that are saved, under the names of their columns and in the order the server names them.
@visibleForTesting
const serviceSavedColumns = [
  'name', 'price_cents', 'active', 'vat_rate_id', 'supply_class', //
  'description', 'duration_minutes', 'category_id', 'is_public',
  'offer_unit', 'offer_resource', 'offer_party_size', 'offer_eligibility', 'offer_fees_cents',
  'offered_as', 'usual_capacity', 'level', 'room_kind', 'delivery', 'session_join',
  'session_buffer_before_minutes', 'session_buffer_after_minutes', 'session_step_minutes', 'session_deposit_percent',
  'promo_price_cents', 'promo_from', 'promo_until',
];

/// Empty text is stored as no value.
String? _stored(String text) => text.trim().isEmpty ? null : text.trim();

/// The values [service] holds, as their columns store them. A value only a newer server knows is left out: this app
/// cannot say what it is.
Map<String, Object?> serviceSavedValues(ServiceItem service) {
  final session = service.session;
  return {
    'name': service.name,
    'price_cents': service.priceCents,
    'active': service.active,
    'vat_rate_id': _stored(service.vatRateId),
    if (service.supplyClass != SupplyClass.unknown) 'supply_class': service.supplyClass.wire,
    ...ServiceDetails.of(service).toRow(),
    if (session.offeredAs != ServiceOffer.unknown) 'offered_as': session.offeredAs?.wire,
    // as they are stored, also beside an item that is not offered as a session
    'usual_capacity': session.usualCapacity,
    'level': _stored(session.level),
    'room_kind': _stored(session.roomKind),
    if (session.delivery != ServiceDelivery.unknown) 'delivery': session.delivery?.wire,
    if (session.join != ServiceJoin.unknown) 'session_join': session.join?.wire,
    ...session.appointment.toRow(),
    ...itemPromotionRow(service.promotion),
  };
}

/// What a save sends: for each value that differs, what the form showed and what it is to be.
typedef ServiceValues = ({Map<String, Object?> seen, Map<String, Object?> changed});

/// The values in which [change] differs from [seen]. One that is the same is in neither map, so nothing of it is sent.
ServiceValues changedServiceValues(ServiceItem seen, ServiceChange change) {
  final shown = {...serviceSavedValues(seen), ...change.told};
  final wanted = <String, Object?>{
    'name': ?change.name?.trim(),
    'price_cents': ?change.priceCents,
    'active': ?change.active,
    if (change.vatRateId case final rate?) 'vat_rate_id': _stored(rate),
    if (change.supplyClass case final supply? when supply != SupplyClass.unknown) 'supply_class': supply.wire,
    ...?change.details?.toRow(),
    ...?change.session?.toRow(),
    if (change.promotion case final promotion?) ...itemPromotionRow(promotion),
  };
  final moved = [
    for (final column in serviceSavedColumns)
      if (wanted.containsKey(column) && !change.left.contains(column) && wanted[column] != shown[column]) column,
  ];
  return (
    seen: {for (final column in moved) column: shown[column]},
    changed: {for (final column in moved) column: wanted[column]},
  );
}

/// The columns of [values] in which [stored] is no longer what was seen, as the server compares them: a value that is
/// already what it is to be is not one of them.
List<String> movedServiceValues(ServiceItem stored, ServiceValues values) {
  final now = serviceSavedValues(stored);
  return [
    for (final MapEntry(key: column, value: seen) in values.seen.entries)
      if (now[column] != seen && now[column] != values.changed[column]) column,
  ];
}

/// [service] with [values] stored in their columns, for a store kept in memory.
ServiceItem serviceWithValues(ServiceItem service, Map<String, Object?> values) {
  final held = serviceSavedValues(service);
  final row = {
    // a value only a newer server knows stays one: no app reads this code either
    for (final column in serviceSavedColumns)
      if (!held.containsKey(column)) column: '?',
    ...held,
    ...values,
  };
  final r = JsonReader.of(row, context: 'services');
  return service.copyWith(
    name: r.string(ItemColumn.name),
    priceCents: r.integer(ItemColumn.price),
    active: r.isTrue(ItemColumn.active),
    vatRateId: r.stringOr(ItemColumn.vatRate),
    supplyClass: SupplyClass.fromWire(r.stringOrNull(ItemColumn.supplyClass)),
    description: r.stringOr(ItemColumn.description),
    durationMinutes: r.intOrNull(ItemColumn.duration),
    categoryId: r.stringOr(ItemColumn.category),
    isPublic: r.isTrue(ItemColumn.isPublic),
    offerTerms: ServiceOfferTerms.fromRow(row),
    session: ServiceSessionFacts.fromRow({...service.session.ruleOverrides, ...row}),
    promotion: itemPromotionFromRow(row),
  );
}

/// Somebody else changed a value of the item since the form showed it; nothing was saved.
class ServiceChangedMeanwhile implements TypedRefusal {
  const ServiceChangedMeanwhile(this.values);

  /// The refusal in the [detail] of the server's answer to a save that named [seen]; null when it says something else.
  static ServiceChangedMeanwhile? fromDetail(Object? detail, {required Map<String, Object?> seen}) {
    if (detail case {'reason': 'changed_meanwhile', 'fields': final List<Object?> fields}) {
      return ServiceChangedMeanwhile([for (final field in fields) ?MovedValue.fromJson(field, seen: seen)]);
    }
    return null;
  }

  /// The values that moved, in the order of the form.
  final List<MovedValue> values;

  @override
  String toString() => 'ServiceChangedMeanwhile(${values.map((v) => v.column).join(', ')})';
}
