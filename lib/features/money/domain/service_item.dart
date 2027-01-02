// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';
import '../../../core/text/collation.dart';
import 'item_promotion.dart';
import 'service_offer_terms.dart';
import 'service_session_facts.dart';

export 'item_promotion.dart';
export 'service_offer_terms.dart';
export 'service_session_facts.dart';

part 'service_item.freezed.dart';

/// A consumable service of the workspace catalog (#123) — coffee,
/// printing, meeting room, ... Owner-priced; deactivated, never deleted.
@freezed
sealed class ServiceItem with _$ServiceItem implements SystemStamped {
  const factory ServiceItem({
    required String id,
    required String workspaceId,
    required String name,
    required int priceCents,
    required bool active,

    /// Which VAT rate this service is taxed at (0072); '' = the
    /// workspace's default rate. The price stays VAT-INCLUSIVE either way.
    @Default('') String vatRateId,
    /// #731 — units on the shelf; null = not tracked (a service, not a
    /// supply).
    int? stock,
    /// #2354 — where the service is supplied for VAT: connected with the
    /// premises (the default) or a general service.
    @Default(SupplyClass.property) SupplyClass supplyClass,
    /// #3552 — what a stranger reads about the service; '' = none.
    @Default('') String description,
    /// #3552 — how long it takes, in minutes; null = not time-based.
    int? durationMinutes,
    /// #3552 — the group it is listed under; '' = none.
    @Default('') String category,
    /// #4529 — the record of that category; '' = none. [category] is its label now.
    @Default('') String categoryId,
    /// #3552 — shown on the public page only when the business says so.
    @Default(false) bool isPublic,
    /// #3552 — the order within its category.
    @Default(0) int sortOrder,
    /// #4547 — its stock is managed (`services.stockable`): what makes it a product rather than a service ([kind]).
    @Default(false) bool stockable,
    /// #4455 — sold at the till and its boards (`services.sellable`): an item off sale stays in the catalogue.
    @Default(true) bool sellable,
    /// A service with a key at the till (`services.at_till`): made on the spot, never counted. Goods have one by being [sellable].
    @Default(false) bool atTill,
    /// Whether the business buys it ([ServiceItem.stockable] goods only): what is not bought is not offered on an order to a supplier.
    @Default(true) bool purchasable,
    /// #3630 -- how it is offered as a session; [ServiceSessionFacts.none] when it is not.
    @Default(ServiceSessionFacts.none) ServiceSessionFacts session,
    /// #4681 -- its promotional price and dates; [ItemPromotion.none] when it has none.
    @Default(ItemPromotion.none) ItemPromotion promotion,
    /// #2833 -- the terms its public price is compared by; [ServiceOfferTerms.none] when none is stated.
    @Default(ServiceOfferTerms.none) ServiceOfferTerms offerTerms,
    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _ServiceItem;
}

/// #4547 -- what an item of the catalogue is: a service, or a product (an item whose stock is managed). Nothing else
/// stores it: the item's stock management decides.
enum ItemKind { service, product }

/// #4874 -- what a member's consumption is chosen from: the services of [items] first, in their order, then the products
/// (their stock managed, #4547). A drink or a snack put on a member's bill is a product, and stays offered.
List<ServiceItem> consumptionChoices(Iterable<ServiceItem> items) => [
  for (final s in items) if (s.kind == ItemKind.service) s,
  for (final s in items) if (s.kind == ItemKind.product) s,
];

/// The ids of those of [services] that are given online and so need no room.
Set<String> onlineServiceIds(Iterable<ServiceItem> services) => {
  for (final service in services)
    if (service.session.delivery == ServiceDelivery.online) service.id,
};

extension ServiceItemKind on ServiceItem {
  ItemKind get kind => stockable ? ItemKind.product : ItemKind.service;

  /// #4681 -- the price it sells at on [day] (a business date): its promotion while [promotionsOn] and the promotion
  /// runs that day, else its own.
  int priceOn(DateTime day, {required bool promotionsOn}) =>
      promotionsOn && promotion.runsOn(day) ? promotion.priceCents! : priceCents;
}

/// The bounds public.services checks (0711): a duration of 5 to 1440 minutes,
/// a description of at most 2000 characters, a category of at most 40. The
/// name's 80 is the editor's own length for one line of a catalogue.
abstract final class ServiceLimits {
  static const int minMinutes = 5;
  static const int maxMinutes = 1440;
  // not-mirrored: the editor's own length for one line of a catalogue, no server check
  static const int nameMaxLength = 80;
  static const int descriptionMaxLength = 2000;
  static const int categoryMaxLength = 40;

  /// Whether [minutes] is a duration the server accepts (null = none).
  static bool durationAccepted(int? minutes) =>
      minutes == null || (minutes >= minMinutes && minutes <= maxMinutes);
}

/// #3552 — what a service says about itself, written together: its
/// description ('' = none), its duration in minutes (null = not time-based),
/// its category ('' = none; named by its identity, #4529) and whether it is shown on the public page.
@immutable
class ServiceDetails {
  const ServiceDetails({
    this.description = '',
    this.durationMinutes,
    this.category = '',
    this.categoryId = '',
    this.isPublic = false,
    this.offerTerms = ServiceOfferTerms.none,
  });

  /// The details [service] carries now.
  factory ServiceDetails.of(ServiceItem service) => ServiceDetails(
    description: service.description,
    durationMinutes: service.durationMinutes,
    category: service.category,
    categoryId: service.categoryId,
    isPublic: service.isPublic,
    offerTerms: service.offerTerms,
  );

  final String description;
  final int? durationMinutes;
  final String category;

  /// #4529 — the identity of the category ('' = none): what is sent, the label being the category's own.
  final String categoryId;
  final bool isPublic;

  /// #2833 -- the terms its public price is compared by.
  final ServiceOfferTerms offerTerms;

  /// The columns of public.services (0711, 1018); '' is stored as null.
  Map<String, Object?> toRow() => {...toCreateRow(), ...offerTerms.toRow()};

  /// The fields create_service_v1 takes (0888, 1018): everything but the offer terms, which are written to the row it
  /// returns ([offerTerms]).
  Map<String, Object?> toCreateRow() => {
    'description': description.trim().isEmpty ? null : description.trim(),
    'duration_minutes': durationMinutes,
    'category_id': categoryId.isEmpty ? null : categoryId,
    'is_public': isPublic,
  };
}

/// #3552 — what an update of a service changes; a null field stays as it is.
@immutable
class ServiceChange {
  const ServiceChange({
    this.name,
    this.priceCents,
    this.active,
    this.vatRateId,
    this.supplyClass,
    this.details,
    this.session,
    this.promotion,
    this.atTill,
    this.told = const {},
    this.left = const {},
  });

  final String? name;
  final int? priceCents;
  final bool? active;

  /// '' = back to the workspace's default rate.
  final String? vatRateId;
  final SupplyClass? supplyClass;
  final ServiceDetails? details;

  /// #3630 -- how it is offered as a session; null leaves it as it is.
  final ServiceSessionFacts? session;

  /// #4681 -- its promotion; [ItemPromotion.none] removes it, null leaves it as it is.
  final ItemPromotion? promotion;

  /// Whether it has a key at the till; null leaves it as it is.
  final bool? atTill;

  /// By column, the values somebody else stored since the form was opened and the person was told of: these count as
  /// what they saw.
  final Map<String, Object?> told;

  /// The columns that stay as they are stored whatever the rest of this says: the person took somebody else's value.
  final Set<String> left;
}

/// #3552 — services grouped by their category, categories in alphabetical
/// order and the uncategorised ('' category) last; within a group by
/// sortOrder, then by name.
List<({String category, List<ServiceItem> services})> groupServicesByCategory(
  Iterable<ServiceItem> services,
) {
  final groups = <String, List<ServiceItem>>{};
  for (final s in services) {
    (groups[s.category.trim()] ??= []).add(s);
  }
  final keys = groups.keys.toList()
    ..sort((a, b) {
      if (a.isEmpty != b.isEmpty) return a.isEmpty ? 1 : -1;
      return compareNames(a, b);
    });
  return [
    for (final k in keys)
      (
        category: k,
        services: groups[k]!
          ..sort((a, b) {
            final byOrder = a.sortOrder.compareTo(b.sortOrder);
            return byOrder != 0
                ? byOrder
                : compareNames(a.name, b.name);
          }),
      ),
  ];
}
