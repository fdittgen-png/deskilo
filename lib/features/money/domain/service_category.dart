// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 (FIN-04) -- a category a service is listed under: the business's own record, with an identity that never changes, a name, a place in
// the order and a retire state. A service keeps the text of its category beside the identity (the label it has now), so the public page
// and the exports read what they read; a retired category stays on the services that hold it and is not offered to another.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// One category of a business.
class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.code,
    required this.label,
    required this.sortOrder,
    required this.retired,
  });

  factory ServiceCategory.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'service_categories');
    return ServiceCategory(
      id: r.string('id'),
      code: r.string('code'),
      label: r.stringOr('label'),
      sortOrder: r.integer('sort_order'),
      retired: r.isTrue('retired') || r.stringOrNull('retired_at') != null,
    );
  }

  final String id;

  /// The stable key of the category: never changes.
  final String code;

  /// The business's own words.
  final String label;
  final int sortOrder;

  /// Retired: not offered to another service, kept on the services that hold it.
  final bool retired;

  ServiceCategory copyWith({String? label, int? sortOrder, bool? retired}) => ServiceCategory(
    id: id,
    code: code,
    label: label ?? this.label,
    sortOrder: sortOrder ?? this.sortOrder,
    retired: retired ?? this.retired,
  );
}

/// Reads and keeps the service categories of a business.
abstract interface class ServiceCategoryRepository {
  /// Every category, active and retired, in the order the business set.
  Future<List<ServiceCategory>> categories(String workspaceId);

  /// A new category (no [id]), or a rename and a new place of [id].
  Future<ServiceCategory> save(String workspaceId, {String? id, required String label, int? sortOrder, required String requestId});

  /// Retires [id], or brings it back.
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId});
}
