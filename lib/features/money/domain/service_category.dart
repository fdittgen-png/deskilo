// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4529 (FIN-04) -- a category a service is listed under: the business's own record, with an identity that never changes, a name, a place in
// the order and a retire state. A service keeps the text of its category beside the identity (the label it has now), so the public page
// and the exports read what they read; a retired category stays on the services that hold it and is not offered to another.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import 'service_activity.dart';

export 'service_activity.dart';

/// One category of a business.
class ServiceCategory {
  const ServiceCategory({
    required this.id,
    required this.code,
    required this.label,
    required this.sortOrder,
    required this.retired,
    this.activity = const ServiceActivity(),
  });

  /// Reads the name, the place and the state of a row; its activity is read in the data layer.
  factory ServiceCategory.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'service_categories');
    return ServiceCategory(
      id: r.string('id'),
      code: r.string('code'),
      label: r.stringOr('label'),
      sortOrder: r.integer('sort_order'),
      retired: r.isTrue('retired') || r.stringOrNull('retired_at') != null,    );
  }

  final String id;

  /// The stable key of the category: never changes.
  final String code;

  /// The business's own words.
  final String label;
  final int sortOrder;

  /// Retired: not offered to another service, kept on the services that hold it.
  final bool retired;

  /// What makes it an activity: its kind, words, booking rules, rooms and teachers.
  final ServiceActivity activity;

  /// Whether it is an activity: any part of its sheet is filled in, a kind, a word, a rule, a room or a teacher. Rooms or
  /// teachers that could not be read count as none.
  bool get isActivity =>
      speaks ||
      activity.rules.isNotEmpty ||
      (activity.roomIds?.isNotEmpty ?? false) ||
      (activity.practitionerIds?.isNotEmpty ?? false);

  /// Whether it has something to say in the words of a page: a kind, or words of its own. An activity that only names
  /// rooms changes no sentence.
  bool get speaks => activity.variant != null || activity.words.values.any((words) => words.isNotEmpty);

  /// The same category with what is given changed.
  ServiceCategory copyWith({String? label, int? sortOrder, bool? retired, ServiceActivity? activity}) => ServiceCategory(
    id: id,
    code: code,
    label: label ?? this.label,
    sortOrder: sortOrder ?? this.sortOrder,
    retired: retired ?? this.retired,
    activity: activity ?? this.activity,
  );
}

/// Reads and keeps the service categories of a business.
abstract interface class ServiceCategoryRepository {
  /// Every category, active and retired, in the order the business set.
  Future<List<ServiceCategory>> categories(String workspaceId);

  /// A new category (no [id]), or a rename and a new place of [id]. [activity] is what changes of the activity
  /// ([ServiceActivity.changesTo]); a field it does not name stays as the server has it.
  Future<ServiceCategory> save(
    String workspaceId, {
    String? id,
    required String label,
    int? sortOrder,
    Map<String, Object?> activity = const {},
    required String requestId,
  });

  /// Retires [id], or brings it back.
  Future<void> setRetired(String workspaceId, String id, {required bool retired, required String requestId});
}
