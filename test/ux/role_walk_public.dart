// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The surfaces a visitor without an account opens: the filters and the map question of Discover, a forgotten password and
// the door to the Demo. A visitor can write nothing, so there is no saved record here.
import 'package:deskilo/core/demo/demo_examples.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/features/directory/providers/directory_providers.dart';
import 'package:deskilo/features/directory/providers/discovery_view_providers.dart';

import 'role_walk_kit.dart';

const Walker _walker = (persona: DemoPersona.member, space: 'pezenas', signedIn: false);

/// What the sign-in service was asked for.
Future<List<String>> _asked(RoleApp app) async => [...app.fixture.auth.resetRequests, ...app.fixture.auth.signUps];

/// A filter for every facility and every way in that a listed business publishes.
Future<List<String>> _published(RoleApp app) async {
  final page = await app.app.read(publicDiscoveryRepositoryProvider).sources();
  final found = <String>{};
  for (final source in page.sources) {
    final cards = await app.app.read(publicDiscoveryRepositoryProvider).workspaces(source, '');
    for (final card in cards.cards) {
      found
        ..addAll([for (final a in card.amenities ?? const <String>[]) 'key:directory-facet-amenity-$a'])
        ..addAll([for (final a in card.accessibility ?? const <String>[]) 'key:directory-facet-access-$a']);
    }
  }
  return [...found];
}

/// The hosts the map would ask.
Future<List<String>> _mapHosts(RoleApp app) async {
  final services = app.app.read(mapServicesProvider);
  return [services.tilesHost, services.geocoderHost];
}

/// What the role walks.
final publicWalks = [
  const SurfaceWalk(
    'the filters of Discover',
    row: 'lib/features/directory/presentation/discovery_facet_filters.dart::DiscoveryFacetFilters._open::showAppSheet>_FacetSheet',
    page: '/discover',
    taps: ['directory-filters-open'],
    facts: _published,
    last: 'directory-filters-show',
    leave: 'back',
  ),
  const SurfaceWalk(
    'the question before the map',
    row: 'lib/features/directory/presentation/map_disclosure_dialog.dart::MapDisclosureDialog.ask::showAppDialog>MapDisclosureDialog',
    page: '/discover',
    // where the two views have no room beside each other, they stand behind one button
    taps: ['?me-choice-menu', 'directory-view-map'],
    facts: _mapHosts,
    last: 'directory-map-continue',
    leave: 'directory-map-stay',
  ),
  SurfaceWalk(
    'a forgotten password',
    row: 'lib/features/auth/presentation/widgets/password_recovery_sheet.dart::showPasswordRecoverySheet::showTask>_PasswordRecoverySheet',
    page: '/auth',
    taps: const ['auth-forgot-password'],
    facts: (app) async => ['Reset password', 'key:reset-email'],
    last: 'reset-primary',
    leave: 'reset-cancel',
    type: const {'reset-email': 'visitor@example.org'},
    store: _asked,
  ),
  SurfaceWalk(
    'the door to the Demo',
    row: 'lib/core/demo/presentation/demo_entry_sheet.dart::_explain::showAppSheet>-',
    page: '/auth',
    taps: const ['demo-entry'],
    facts: (app) async => [for (final e in DemoExample.values) 'key:demo-example-${e.name}'],
    last: 'demo-example-personal',
    leave: 'back',
    store: _asked,
  ),
];

/// Declares the tests of the role. They run from the test file of the same name, because the coverage test reads the table
/// above and a test file must not import another one.
void walkPublic() => walkRole(
  'public',
  _walker,
  publicWalks,
);
