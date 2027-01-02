// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the fields of the form for services hold while it is open: read from the service it was opened with, turned into
// the draft that is saved, and changed in one place when the person takes what somebody else stored meanwhile.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show SupplyClass;
import 'package:flutter/widgets.dart';

import '../../../../core/failure/item_column.dart';
import '../../../../core/failure/moved_value.dart';
import '../../../../core/format/cents.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/ui/moved_values.dart';
import '../../application/save_service.dart';
import '../../domain/service_item.dart';
import '../../domain/service_saved_values.dart';
import 'service_moved_words.dart';
import 'service_offer_terms_fields.dart';
import 'service_own_words_fields.dart' show typedServiceDuration;
import 'service_promotion_fields.dart';
import 'service_session_fields.dart';

/// The values of the fields of one open form.
class ServiceFormValues extends ChangeNotifier {
  /// The values of [service]; those of a new one when it is null.
  ServiceFormValues(this.service, {required this.supplyClass})
    : name = TextEditingController(text: service?.name ?? ''),
      price = TextEditingController(text: service == null ? '' : centsToMajor(service.priceCents)),
      description = TextEditingController(text: service?.description ?? ''),
      duration = TextEditingController(text: service?.durationMinutes?.toString() ?? ''),
      category = ValueNotifier((id: service?.categoryId ?? '', label: service?.category ?? '')),
      active = service?.active ?? true,
      isPublic = service?.isPublic ?? false,
      atTill = service?.atTill ?? false,
      vatRateId = service?.vatRateId ?? '',
      session = ServiceSessionDraft(service?.session ?? ServiceSessionFacts.none),
      promotion = _promotionOf(service?.promotion ?? ItemPromotion.none),
      terms = _termsOf(service?.offerTerms ?? ServiceOfferTerms.none);

  /// The service as the form was opened with it.
  final ServiceItem? service;
  final TextEditingController name;
  final TextEditingController price;
  final TextEditingController description;
  final TextEditingController duration;
  final ValueNotifier<({String id, String label})> category;
  bool active;
  bool isPublic;
  bool atTill;
  String vatRateId;
  SupplyClass supplyClass;

  /// Changes the values without a controller of their own and says so to the form.
  void change({bool? active, bool? isPublic, bool? atTill, String? vatRateId, SupplyClass? supplyClass}) {
    this.active = active ?? this.active;
    this.isPublic = isPublic ?? this.isPublic;
    this.atTill = atTill ?? this.atTill;
    this.vatRateId = vatRateId ?? this.vatRateId;
    this.supplyClass = supplyClass ?? this.supplyClass;
    notifyListeners();
  }

  /// #3630 -- how it is offered as a session, while the sessions are on.
  ServiceSessionDraft session;

  /// #4681 -- its promotion, while the promotions are on.
  ServicePromotionDraft promotion;

  /// #2833 -- the terms its public price is compared by.
  ServiceOfferTermsDraft terms;

  /// The fields of the promotion, showing [held].
  static ServicePromotionDraft _promotionOf(ItemPromotion held) =>
      ServicePromotionDraft(held, priceText: held.priceCents == null ? '' : centsToMajor(held.priceCents!));

  /// The fields of the terms of the public price, showing [held].
  static ServiceOfferTermsDraft _termsOf(ServiceOfferTerms held) =>
      ServiceOfferTermsDraft(held, feesText: held.feesCents == null ? '' : centsToMajor(held.feesCents!));

  /// Lets go of the controllers of the fields too.
  @override
  void dispose() {
    for (final held in <ChangeNotifier>[name, price, description, duration, category, session, promotion, terms]) {
      held.dispose();
    }
    super.dispose();
  }

  /// What the fields say, read with [format]. The [promotions], the [sessions] and the key at the [till] are left as they are
  /// stored while these are off; [storedPrice] stands for the price where the form does not ask it.
  ServiceDraft draft(AppFormat format, {required bool promotions, required bool sessions, bool till = false, int? storedPrice}) {
    final minutes = typedServiceDuration(duration.text);
    final promoted = promotions ? promotion.promotion(format) : null;
    final compared = terms.terms(format);
    return ServiceDraft(
      name: name.text,
      priceCents: storedPrice ?? (price.text.trim().isEmpty ? null : format.parseMinor(price.text)),
      active: active,
      vatRateId: vatRateId,
      supplyClass: supplyClass,
      durationIsMinutes: minutes.isMinutes,
      details: ServiceDetails(
        description: description.text,
        durationMinutes: minutes.minutes,
        category: category.value.label,
        categoryId: category.value.id,
        isPublic: isPublic,
        // #2833 -- kept as they were when a number typed is not one (the problem is shown, nothing is sent)
        offerTerms: compared ?? service?.offerTerms ?? ServiceOfferTerms.none,
      ),
      session: sessions ? session.facts : null,
      promotion: promoted,
      atTill: till ? atTill : null,
      promotionIsPrice: !promotions || promoted != null,
      offerTermsAreNumbers: compared != null,
    );
  }

  /// The columns a save leaves as they are stored although the fields say something else: values the person took over from
  /// somebody else that have no field on the screen, or that stand behind another choice of the session's fields. The
  /// dates of a promotion are not among them: without its price it has none, and the server keeps none.
  Set<String> leftAlone(MovedValues moved) => {...moved.left, ...moved.taken.intersection(_hiddenInSession)};

  /// The columns of the session that its fields do not show as it is offered now.
  Set<String> get _hiddenInSession {
    final facts = session.facts;
    return {
      if (!facts.offered) ...{'usual_capacity', 'level', 'room_kind', 'delivery'},
      if (!facts.joinable) 'session_join',
      if (facts.offeredAs != ServiceOffer.appointment) ...AppointmentTimes.business.toRow().keys,
    };
  }

  /// Puts [value], stored by somebody else, into its field; everything else typed stays.
  void put(MovedValue value, AppFormat format) {
    final now = value.now;
    switch (value.column) {
      case ItemColumn.name:
        name.text = '$now';
      case ItemColumn.price:
        price.text = centsToMajor(now! as int);
      case ItemColumn.description:
        description.text = now as String? ?? '';
      case ItemColumn.duration:
        duration.text = now?.toString() ?? '';
      case ItemColumn.category:
        category.value = (id: now as String? ?? '', label: value.label ?? '');
      case ItemColumn.isPublic:
        isPublic = now! as bool;
      case ItemColumn.atTill:
        atTill = now! as bool;
      case ItemColumn.active:
        active = now! as bool;
      case ItemColumn.vatRate:
        vatRateId = now as String? ?? '';
      case ItemColumn.supplyClass:
        supplyClass = SupplyClass.fromWire(now as String?);
      default:
        _putInGroup(value, format);
    }
    notifyListeners();
  }

  /// The values of the groups taken over so far, by column.
  final Map<String, Object?> _takenOver = {};

  /// Shows a group of fields anew with [value] in it and the rest of the group as it was typed; where something typed
  /// cannot be read, as the form was opened with it and with what was taken over since.
  void _putInGroup(MovedValue value, AppFormat format) {
    final seen = serviceWithValues(service!, _takenOver);
    _takenOver[value.column] = value.now;
    final group = serviceWithValues(
      seen.copyWith(
        session: session.facts,
        promotion: promotion.promotion(format) ?? seen.promotion,
        offerTerms: terms.terms(format) ?? seen.offerTerms,
      ),
      {value.column: value.now},
    );
    final ChangeNotifier before;
    if (serviceSessionColumns.contains(value.column)) {
      before = session;
      session = ServiceSessionDraft(group.session);
    } else if (servicePromotionColumns.contains(value.column)) {
      before = promotion;
      promotion = _promotionOf(group.promotion);
    } else if (serviceOfferTermsColumns.contains(value.column)) {
      before = terms;
      terms = _termsOf(group.offerTerms);
    } else {
      return;
    }
    // its fields let go of it with this frame
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }
}
