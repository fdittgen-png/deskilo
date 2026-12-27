// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5208 — the site a resource of a Demo plan lies on: its level's, as
// `purchase_resource_site` (0587) answers it on the server.
import '../../../features/workspace/domain/cost_allocation.dart';
import 'floor_plan_repository.dart';

/// The site of the [kind] resource [id] of [plan]; null when it has none.
String? demoResourceSite(FakeFloorPlanRepository plan, String kind, String id) {
  String? levelSite(String? levelId) =>
      plan.levels.where((l) => l.id == levelId).firstOrNull?.siteId;
  String? officeSite(String? officeId) => levelSite(
    plan.offices.where((o) => o.id == officeId).firstOrNull?.levelId,
  );
  String? deskSite(String? deskId) => officeSite(
    plan.desks.where((d) => d.id == deskId).firstOrNull?.officeId,
  );
  return switch (kind) {
    'level' => levelSite(id),
    'office' => officeSite(id),
    'desk' => deskSite(id),
    'seat' => deskSite(
      plan.seats.where((s) => s.id == id).firstOrNull?.deskId,
    ),
    _ => null,
  };
}

/// The offices of the site [siteId] by their id; a floor without a site belongs to [defaultSiteId], as on the server.
List<String> demoSiteOffices(FakeFloorPlanRepository plan, String siteId, {String? defaultSiteId}) {
  final levels = {
    for (final l in plan.levels)
      if ((l.siteId ?? defaultSiteId) == siteId) l.id,
  };
  return [
    for (final o in plan.offices)
      if (levels.contains(o.levelId)) o.id,
  ]..sort();
}

/// [shares] with the part of each site on its offices in equal parts, the units left one by one from the first office on.
/// A site without an office keeps its part; an office that takes from two weights is one share with the sum.
List<AllocationShare> demoLandedShares(List<AllocationShare> shares, List<String> Function(String siteId) officesOf) {
  final landed = <(String, String), int>{};
  void add(String kind, String id, int minor) => landed[(kind, id)] = (landed[(kind, id)] ?? 0) + minor;
  for (final s in shares) {
    final offices = s.resourceKind == 'site' ? officesOf(s.resourceId) : const <String>[];
    if (offices.isEmpty) add(s.resourceKind, s.resourceId, s.minor);
    final part = s.minor.abs();
    for (final (i, id) in offices.indexed) {
      add('office', id, s.minor.sign * (part ~/ offices.length + (i < part % offices.length ? 1 : 0)));
    }
  }
  final keys = landed.keys.toList()..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  return [for (final k in keys) AllocationShare(resourceKind: k.$1, resourceId: k.$2, minor: landed[k]!)];
}
