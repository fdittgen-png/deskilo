// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3603 — every route shown on the desk declares its place in the business's
// navigation (route_classes.dart), and that place is an entry or a group the
// navigation already has: the desk selects it and names it in the top bar
// and the window title. A place nobody offers would select nothing forever;
// a desk route without one would leave the navigation blank on its page.
import 'dart:io';

import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/app/shell/shell_branch.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';

/// The keys and group ids the navigation's sources declare.
Set<String> _knownPlaces() {
  // The entries, and the groups' entries kept in files of their own
  // (`shell_sales_entries.dart`, `shell_cash_entries.dart`).
  final entries = [
    for (final f in filesWithExtension('lib/app/shell', '_entries.dart'))
      f.readAsStringSync(),
  ].join('\n');
  final groups = File('lib/app/shell/shell_nav_groups.dart').readAsStringSync();
  final destinations = File('lib/app/shell/shell_destinations.dart')
      .readAsStringSync();
  final branches = File('lib/app/shell/shell_branch.dart').readAsStringSync();
  return {
    for (final m in RegExp(r"'(drawer-[a-z-]+)'").allMatches(entries))
      m.group(1)!,
    // The tab entries: `drawer-tab-<branch>` for each ShellBranch constant.
    for (final m in RegExp(
      r'static const int \w+ = (\d+);',
    ).allMatches(branches))
      'drawer-tab-${m.group(1)}',
    // The destinations opened by location: `drawer-nav-<id>`.
    for (final m in RegExp(
      r"ShellNav\(\s*'(\w+)',[^)]*location:",
    ).allMatches(destinations))
      'drawer-nav-${m.group(1)}',
    // The groups: `NavGroup('id'` and `group('id'`. A second level
    // (`<group>-operations`, `-reports`, `-setup`) is not a place: it is
    // absent for a person the group shows one level only.
    for (final m in RegExp(
      r"\b(?:NavGroup|group)\(\s*'(\w+)'",
    ).allMatches(groups))
      m.group(1)!,
  };
}

void main() {
  test('every desk route declares a place the navigation has', () {
    final known = _knownPlaces();
    expect(
      known,
      containsAll(['drawer-members', 'drawer-tab-3', 'reporting', 'sales']),
      reason: 'the sources moved: update the patterns above',
    );
    final missing = [
      for (final r in routeRules)
        if (r.chrome == RouteChrome.desk && r.place == null) r.pattern,
    ];
    expect(missing, isEmpty, reason: 'declare place: in route_classes.dart');
    final unknown = [
      for (final r in routeRules)
        if (r.place != null && !known.contains(r.place))
          '${r.pattern} → ${r.place}',
    ];
    expect(
      unknown,
      isEmpty,
      reason: 'a place is an entry key or a group id that exists today',
    );
    final onLevel = [
      for (final r in routeRules)
        if (RegExp(r'-(operations|reports|setup)$').hasMatch(r.place ?? ''))
          '${r.pattern} → ${r.place}',
    ];
    expect(
      onLevel,
      isEmpty,
      reason: 'place a route on an entry or on a group, never on a level',
    );
  });

  test('a place outside the desk is a mistake', () {
    final stray = [
      for (final r in routeRules)
        if (r.place != null && r.chrome != RouteChrome.desk) r.pattern,
    ];
    expect(stray, isEmpty);
  });

  test('a tab is named by its constant, and each tab is placed on itself', () {
    final table = File('lib/app/route_classes.dart').readAsStringSync();
    expect(
      RegExp(r"'drawer-tab-\d").allMatches(table),
      isEmpty,
      reason:
          'write drawer-tab-\${ShellBranch.x}: a digit would select '
          'another tab silently if the tabs were renumbered',
    );
    for (final (path, branch) in [
      ('/messages', ShellBranch.messages),
      ('/calendar', ShellBranch.calendar),
      ('/directory', ShellBranch.directory),
      ('/money', ShellBranch.money),
    ]) {
      expect(placeOf(path), 'drawer-tab-$branch', reason: path);
    }
    expect(placeOf('/reserve'), 'drawer-reserve');
  });
}
