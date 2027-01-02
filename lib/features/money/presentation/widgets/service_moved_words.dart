// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The words of the note about a value of a service somebody else changed: what is stored as an id or a code is said as
// the form for services says it.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass, VatRate;

import '../../../../core/failure/item_column.dart';
import '../../../../core/failure/moved_value.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/ui/moved_value_words.dart';
import '../../../../core/ui/moved_values.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/service_item.dart';
import 'service_offer_terms_fields.dart';

/// The columns of how a service is offered as a session: one group of fields.
const serviceSessionColumns = {
  'offered_as', 'usual_capacity', 'level', 'room_kind', 'delivery', 'session_join', //
  'session_buffer_before_minutes', 'session_buffer_after_minutes', 'session_step_minutes', 'session_deposit_percent',
};

/// The columns of the promotion: one group of fields.
const servicePromotionColumns = {'promo_price_cents', 'promo_from', 'promo_until'};

/// The columns of the terms the public price is compared by: one group of fields.
const serviceOfferTermsColumns = {
  'offer_unit', 'offer_resource', 'offer_party_size', 'offer_eligibility', 'offer_fees_cents', //
};

/// The words for [value] of [seen], the service as the form showed it; amounts in [currency].
MovedValueWords serviceMovedValueWords(
  AppLocalizations l10n,
  AppFormat format,
  MovedValue value, {
  required ServiceItem seen,
  required Iterable<VatRate> rates,
  String? currency,
}) => itemMovedValueWords(
  l10n,
  format,
  value,
  currency: currency,
  labels: (
    field: _field(l10n, value.column),
    seen: switch (value.column) {
      ItemColumn.vatRate => rates.where((r) => r.id == value.seen).firstOrNull?.label,
      'category_id' when seen.categoryId == value.seen && seen.category.isNotEmpty => seen.category,
      _ => _code(l10n, value.column, value.seen),
    },
    now: value.label ?? _code(l10n, value.column, value.now),
  ),
);

/// The label of the field that holds [column], for those the sentence has no name for.
String _field(AppLocalizations l10n, String column) => _fields[column]?.call(l10n) ?? column;

/// By column, the label the form for services gives its field.
final Map<String, String Function(AppLocalizations)> _fields = {
  'is_public': (l) => l.servicesPublic,
  'at_till': (l) => l.servicesAtTill,
  'supply_class': (l) => l.featureMore,
  'offer_unit': (l) => l.serviceOfferUnit,
  'offer_resource': (l) => l.serviceOfferResource,
  'offer_party_size': (l) => l.serviceOfferPartySize,
  'offer_eligibility': (l) => l.serviceOfferEligibility,
  'offer_fees_cents': (l) => l.serviceOfferFees,
  'offered_as': (l) => l.servicesOfferedAs,
  'usual_capacity': (l) => l.servicesUsualCapacity,
  'level': (l) => l.servicesLevel,
  'room_kind': (l) => l.servicesRoomKind,
  'delivery': (l) => l.servicesOnline,
  'session_join': (l) => l.servicesJoinMode,
  'session_buffer_before_minutes': (l) => l.servicesBufferBefore,
  'session_buffer_after_minutes': (l) => l.servicesBufferAfter,
  'session_step_minutes': (l) => l.servicesAppointmentStep,
  'session_deposit_percent': (l) => l.servicesDepositPercent,
  'promo_price_cents': (l) => l.servicePromoPrice,
  'promo_from': (l) => '${l.servicePromoSection}, ${l.bookPeriodsFrom}',
  'promo_until': (l) => '${l.servicePromoSection}, ${l.bookPeriodsTo}',
};

/// The words for a [stored] code of [column]; null for a value that is said as it is.
String? _code(AppLocalizations l10n, String column, Object? stored) => switch ((column, stored)) {
  ('supply_class', final String wire) => switch (SupplyClass.fromWire(wire)) {
    SupplyClass.property => l10n.supplyClassProperty,
    SupplyClass.general => l10n.supplyClassGeneral,
    SupplyClass.unknown => l10n.supplyClassUnknown,
  },
  ('offered_as', _) => switch (ServiceOffer.of(stored as String?)) {
    null => l10n.servicesOfferedNone,
    ServiceOffer.klass => l10n.servicesOfferedClass,
    ServiceOffer.appointment => l10n.servicesOfferedAppointment,
    ServiceOffer.course => l10n.servicesOfferedCourse,
    ServiceOffer.unknown => l10n.servicesOfferedUnknown,
  },
  // the form has a switch for it
  ('delivery', _) => l10n.movedValueSwitch(stored == ServiceDelivery.online.wire ? 'yes' : 'no'),
  ('session_join', _) => switch (ServiceJoin.of(stored as String?)) {
    null => l10n.servicesJoinModeBusiness,
    ServiceJoin.direct => l10n.settingChoiceSessionsJoinModeDirect,
    ServiceJoin.request => l10n.settingChoiceSessionsJoinModeRequest,
    ServiceJoin.unknown => l10n.servicesOfferedUnknown,
  },
  ('offer_unit', final String wire) => switch (ServiceOfferUnit.fromWire(wire)) {
    final unit? => serviceOfferUnitLabel(l10n, unit),
    null => wire,
  },
  ('offer_resource', final String wire) => serviceOfferResourceLabel(l10n, wire),
  ('offer_eligibility', final String wire) => serviceOfferEligibilityLabel(l10n, wire),
  _ => null,
};
