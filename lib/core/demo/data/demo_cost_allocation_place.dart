// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5208 — the site a resource of a Demo plan lies on: its level's, as
// `purchase_resource_site` (0587) answers it on the server.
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
