// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One entry of the menu as data, and whether it is where the reader is. The entries themselves are in
// shell_drawer_entries.dart.

import 'package:flutter/material.dart';

import '../route_classes.dart' show placeOf;

/// One destination of the drawer.
class DrawerEntry {
  const DrawerEntry(
    this.key,
    this.icon,
    this.label,
    this.onTap, {
    this.selected = false,
    this.route,
    this.tabs = const [],
    this.words,
    this._address,
  });
  final String key;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final String? route;

  /// The address of an entry that has no [route] to be current on: a section of a page, a tab.
  final String? _address;

  /// Where the entry leads, for a link to it; null where it has no address.
  String? get address => _address ?? route;

  /// The tabs of this page that have an address of their own. The menu does not list them; the search finds them by
  /// name, under the same rights as the entry.
  final List<DrawerEntryTab> tabs;

  /// The everyday words, separated by commas, by which the search finds this page besides its name.
  final String? words;
}

/// One tab of a page the menu opens: the [key] its search result is known by, its name and its address.
typedef DrawerEntryTab = ({String key, String label, String route});

/// Whether [e] is where [path] is. #3603 — a route that declares its place
/// (route_classes.dart) selects that entry alone, so a page opened from a
/// destination keeps it selected; otherwise an entry is current on its own
/// route and below it.
bool entryIsCurrent(DrawerEntry e, String path) {
  if (e.selected) return true;
  final place = placeOf(path);
  if (place != null) return e.key == place;
  final route = e.route;
  return route != null && (path == route || path.startsWith('$route/'));
}
