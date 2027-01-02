// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3552 — the one write of a service, from the services screen and from the
// setup guide's services step alike: the draft is checked here (a name, a
// price, a duration in range) before anything is sent; the sheet shows each
// problem under its own field.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../domain/commercial_terms_repository.dart';
import '../domain/service_item.dart';
import '../providers/money_queries_providers.dart';

part 'save_service.g.dart';

/// What the editor holds when the owner saves.
class ServiceDraft {
  const ServiceDraft({
    required this.name,
    required this.priceCents,
    this.active = true,
    this.vatRateId = '',
    this.supplyClass = SupplyClass.property,
    this.details = const ServiceDetails(),
    this.durationIsMinutes = true,
    this.session,
    this.promotion,
    this.atTill,
    this.promotionIsPrice = true,
    this.offerTermsAreNumbers = true,
  });

  final String name;

  /// Null when the typed price is not a price.
  final int? priceCents;
  final bool active;

  /// '' = the workspace's default rate.
  final String vatRateId;
  final SupplyClass supplyClass;
  final ServiceDetails details;

  /// False when the typed duration is not a whole number of minutes (the
  /// range of [ServiceDetails.durationMinutes] is checked here, not there).
  final bool durationIsMinutes;

  /// #3630 -- how it is offered as a session; null leaves it as it is (the sessions are off, or the sheet did not show it).
  final ServiceSessionFacts? session;

  /// #4681 -- its promotion; null leaves it as it is (the promotions are off), [ItemPromotion.none] removes it.
  final ItemPromotion? promotion;

  /// Whether it has a key at the till; null leaves it as it is (the business has no till).
  final bool? atTill;

  /// #4681 -- false when a promotional price was typed that is not a price.
  final bool promotionIsPrice;

  /// #2833 -- false when a party size or fees were typed that are not ones the server keeps.
  final bool offerTermsAreNumbers;
}

/// A field of the draft that cannot be saved as it is.
enum ServiceProblem {
  name,
  price,
  duration,
  offeredWithoutDuration,
  usualCapacity,
  promotionPrice,
  promotionDates,
  offerTerms, // #2833
  appointmentTimes, // #3637
}

/// The problems of [draft], none when it can be saved.
Set<ServiceProblem> serviceProblems(ServiceDraft draft) => {
  if (draft.name.trim().isEmpty) ServiceProblem.name,
  if (draft.priceCents == null || draft.priceCents! < 0) ServiceProblem.price,
  if (!draft.durationIsMinutes ||
      !ServiceLimits.durationAccepted(draft.details.durationMinutes))
    ServiceProblem.duration,
  // #3630 -- a service offered as a session has a duration (1065), and its usual capacity is one the server keeps
  if (draft.session?.offered ?? false) ...{
    if (draft.details.durationMinutes == null) ServiceProblem.offeredWithoutDuration,
    if (draft.session!.usualCapacity case final c? when c < 1 || c > ServiceSessionFacts.maxUsualCapacity)
      ServiceProblem.usualCapacity,
    // #3637 -- an appointment's buffers and step inside the bounds the server keeps
    if (draft.session!.offeredAs == ServiceOffer.appointment && !draft.session!.appointment.valid)
      ServiceProblem.appointmentTimes,
  },
  // #4681 -- a promotion the server keeps: above zero, below the regular price, ending on or after it starts
  if (!draft.promotionIsPrice) ServiceProblem.promotionPrice,
  // #2833 -- a party size of 1 to 1000 and fees of 0 or more (the checks of public.services)
  if (!draft.offerTermsAreNumbers) ServiceProblem.offerTerms,
  if (draft.priceCents case final regular?) ...switch (draft.promotion?.problem(regular)) {
    ItemPromotionProblem.price => {ServiceProblem.promotionPrice},
    ItemPromotionProblem.dates => {ServiceProblem.promotionDates},
    null => const <ServiceProblem>{},
  },
};

class SaveService {
  const SaveService(this._terms);
  final CommercialTermsRepository _terms;

  /// Creates [draft] in [workspaceId]'s catalogue (under [requestId], one per sheet: a retry answers the first
  /// service, #4376), or saves what it makes different of [seen], the item the form was opened with. [told] and [left] are
  /// what the person was told somebody else had changed ([ServiceChange.told], [ServiceChange.left]).
  /// Throws [ArgumentError] for a draft with problems: nothing is sent.
  Future<ServiceItem> save(
    String workspaceId,
    ServiceDraft draft, {
    ServiceItem? seen,
    Map<String, Object?> told = const {},
    Set<String> left = const {},
    String? requestId,
  }) {
    if (serviceProblems(draft).isNotEmpty) {
      throw ArgumentError('the service draft has problems');
    }
    final vat = draft.vatRateId.isEmpty ? null : draft.vatRateId;
    // #4441 — a class this app does not know is never sent: a new service is
    // not made with it, and an edited one keeps the class the server has.
    final known = draft.supplyClass == SupplyClass.unknown ? null : draft.supplyClass;
    if (seen == null && known == null) {
      throw ArgumentError('a service is not created with an unknown supply class');
    }
    if (seen != null) {
      return _terms.updateService(
        seen,
        ServiceChange(
          name: draft.name.trim(),
          priceCents: draft.priceCents,
          active: draft.active,
          vatRateId: draft.vatRateId,
          supplyClass: known,
          details: draft.details,
          session: draft.session,
          promotion: draft.promotion,
          atTill: draft.atTill,
          told: told,
          left: left,
        ),
      );
    }
    return _create(workspaceId, draft, vat: vat, supplyClass: known!, requestId: requestId);
  }

  /// Changes what the form for goods shows of [seen] and nothing else: a null field is not sent, so the duration, the
  /// place of supply, the promotion and all the rest stay as they are stored.
  Future<ServiceItem> changeGoods(
    ServiceItem seen, {
    String? name,
    int? priceCents,
    String? vatRateId,
    String? description,
  }) {
    if ((name != null && name.trim().isEmpty) || (priceCents != null && priceCents < 0)) {
      throw ArgumentError('goods have a name and a price of nothing or more');
    }
    final held = ServiceDetails.of(seen);
    return _terms.updateService(
      seen,
      ServiceChange(
        name: name?.trim(),
        priceCents: priceCents,
        vatRateId: vatRateId,
        details: description == null
            ? null
            : ServiceDetails(
                description: description,
                durationMinutes: held.durationMinutes,
                category: held.category,
                categoryId: held.categoryId,
                isPublic: held.isPublic,
                offerTerms: held.offerTerms,
              ),
      ),
    );
  }

  /// Changes of [seen], whose stock is kept, what the form for goods does not hold: its category, the public page with
  /// its terms, its promotion and whether it is active. All the rest stays as it is stored. [told] and [left] as in [save].
  Future<ServiceItem> changeBesideGoods(
    ServiceItem seen,
    ServiceDraft draft, {
    Map<String, Object?> told = const {},
    Set<String> left = const {},
  }) {
    if (serviceProblems(draft).isNotEmpty) {
      throw ArgumentError('the service draft has problems');
    }
    final held = ServiceDetails.of(seen);
    return _terms.updateService(
      seen,
      ServiceChange(
        active: draft.active,
        promotion: draft.promotion,
        details: ServiceDetails(
          description: held.description,
          durationMinutes: held.durationMinutes,
          category: draft.details.category,
          categoryId: draft.details.categoryId,
          isPublic: draft.details.isPublic,
          offerTerms: draft.details.offerTerms,
        ),
        told: told,
        left: left,
      ),
    );
  }

  /// A new service, then (#3630) how it is offered as a session and whether it has a key at the till: the create keeps its replayed request id, and the session
  /// facts are one update of the service it answered.
  Future<ServiceItem> _create(String workspaceId, ServiceDraft draft,
      {required String? vat, required SupplyClass supplyClass, required String? requestId}) async {
    final made = await _terms.createService(
      workspaceId,
      name: draft.name.trim(),
      priceCents: draft.priceCents!,
      vatRateId: vat,
      supplyClass: supplyClass,
      details: draft.details,
      requestId: requestId,
    );
    final session = draft.session;
    // #4681 -- and its promotion, in the same one update: the create command takes none of them
    final promotion = draft.promotion;
    final offered = session != null && session.offered;
    final promoted = promotion != null && promotion.isSet;
    final atTill = draft.atTill ?? false;
    if (!offered && !promoted && !atTill) return made;
    return _terms.updateService(
      made,
      ServiceChange(session: offered ? session : null, promotion: promoted ? promotion : null, atTill: atTill ? true : null),
    );
  }
}

/// The one write of a service.
@riverpod
SaveService saveService(Ref ref) =>
    SaveService(ref.watch(commercialTermsProvider));
