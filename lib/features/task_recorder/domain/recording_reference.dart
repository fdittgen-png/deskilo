// SPDX-License-Identifier: AGPL-3.0-or-later

import 'action_registry.dart';
import 'coverage_manifest.dart';

/// The pages a recording and a guide may name: the patterns the router
/// registers ("/money/quotes/:id") and four tabs. The pattern is the whole
/// rule: an address with an id in it, a query or an external link is not
/// among them, so it can never be written down.
bool isGuideDestination(String value) =>
    uiRoutes.contains(value) || guideMeDestinations.contains(value);

const guideMeDestinations = {
  '/me?tab=home',
  '/me?tab=discover',
  '/me?tab=messages',
  '/me?tab=me',
};

/// [pattern], as the router matched it, when it names a page of the app.
String? guidePageOf(String? pattern) =>
    pattern != null && isGuideDestination(pattern) ? pattern : null;

/// The manifest's row of the record page [page].
RouteCoverage? _recordRow(String page) => isPagePattern(page)
    ? routeCoverage.where((row) => row.route == page).firstOrNull
    : null;

/// What kind of record [page] shows; null on every other page.
RecordKind? recordKindOf(String page) => _recordRow(page)?.record;

/// The page that lists the records of the record page [page]: the nearest
/// registered page above its id, or the one the manifest names. Null for a
/// kind without a list.
String? guideListOf(String page) {
  if (!isPagePattern(page)) return null;
  if (_recordRow(page)?.list case final list?) return list;
  var above = page.substring(0, page.indexOf('/:'));
  while (above.isNotEmpty) {
    if (uiRoutes.contains(above)) return above;
    above = above.substring(0, above.lastIndexOf('/'));
  }
  return null;
}

/// The page a guide can open by itself for a step on [page]: the page, or
/// the list of a record that only the reader can choose.
String? guideEntryOf(String page) =>
    isPagePattern(page) ? guideListOf(page) : page;

const Map<String, String> guideSurfaceRoutes = {
  RecorderSurfaces.reserve: '/reserve',
  RecorderSurfaces.bookingSheet: '/reserve',
  RecorderSurfaces.myReservation: '/reserve',
  RecorderSurfaces.reservationDetail: '/calendar',
  RecorderSurfaces.calendar: '/calendar',
  RecorderSurfaces.eventDecisions: '/calendar',
  RecorderSurfaces.workspaceFeatures: '/features',
  RecorderSurfaces.roles: '/roles',
  RecorderSurfaces.validationRules: '/validation',
};
