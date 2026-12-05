// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4673 -- the owner's rule: there is no page a person cannot reach from the menu. Every page of the business (a desk
// route of the route table) is opened by a menu entry (the bar, the drawer, the desk sidebar or a group), or from a
// parent that is itself reached and that a page links it from: its `openedFrom:`, the list it is a detail of, or the
// route of the entry its place names. A route the menu opens is placed on an entry that opens it. Class booking was
// a page no entry opened, placed on Reserve, which opens the places: this is the test that finds that.
import 'dart:io';

import 'package:deskilo/app/route_classes.dart';
import 'package:flutter_test/flutter_test.dart';

import 'lint_sources.dart';
import 'route_reachability.dart';

/// Files that name a route without being a way to it: the route tables and guards, the recorder's and the help's
/// references, the Demo's tour links and the search's results (search is not the menu).
const _notNavigation = [
  'lib/app/routes/',
  'lib/app/router.dart',
  'lib/app/route_classes.dart',
  'lib/app/route_access.dart',
  'lib/app/route_policy.dart',
  'lib/app/search_wiring.dart',
  'lib/app/shell/shell_routes.dart',
  'lib/core/navigation/routes.dart',
  'lib/core/demo/demo_link.dart',
  'lib/core/help/help_tips.dart',
  'lib/features/task_recorder/',
  'lib/features/workspace/domain/setup_level_demo.dart',
  'lib/l10n/',
];

/// Routes that are not pages: a link from outside the app that opens a sheet of a page the person reaches in the app.
/// Each says which. The list only shrinks.
const _landings = {
  '/space/:kind/:id': 'a space link in a mirrored message: opens the booking sheet of the space over Reserve, as the plan does',
};

String _read(String path) => File(path).readAsStringSync();

void main() {
  final routes = routesOf(_read('lib/core/navigation/routes.dart'));
  final libFiles = {
    for (final f in handWrittenDartFiles('lib')) f.path: f.readAsStringSync(),
  };
  // Top-level constants holding a path (`const String businessTaskWizardRoute = '/business-task-wizard'`).
  final names = {
    for (final text in libFiles.values)
      for (final m in RegExp(
        r"^(?:const|final) (?:String )?(\w+)\s*=\s*'(/[^'$]*)'",
        multiLine: true,
      ).allMatches(text))
        m.group(1)!: m.group(2)!,
  };
  final roots = [
    for (final body in callBodies(
      _read('lib/app/shell/shell_routes.dart'),
      'StatefulShellBranch',
    ))
      RegExp(r"path:\s*'([^']+)'").firstMatch(body)!.group(1)!,
  ];
  final branches = {
    for (final m in RegExp(
      r'static const int (\w+) = (\d+);',
    ).allMatches(_read('lib/app/shell/shell_branch.dart')))
      m.group(1)!: int.parse(m.group(2)!),
  };
  Set<String> functionTargets(String function) {
    for (final text in libFiles.values) {
      final at = RegExp('\\b$function\\(\\{?[^)]*\\)\\s*\\{').firstMatch(text);
      if (at == null) continue;
      final body = text.substring(at.end - 1, closingOf(text, at.end - 1));
      return {
        for (final m in RegExp(r"'(/[^'$?]+)").allMatches(body)) m.group(1)!,
        for (final m in RegExp(r'Routes\.(\w+)\b').allMatches(body))
          ?routes.constants[m.group(1)],
      };
    }
    return const {};
  }

  final shellSources = [
    for (final f in filesWithExtension('lib/app/shell', '.dart'))
      f.readAsStringSync(),
  ];
  final menu = menuTargets(
    shellSources,
    routeConstants: routes.constants,
    names: names,
    roots: roots,
    branches: branches,
    functionTargets: functionTargets,
  );
  // The destinations opened by their location (`ShellNav('overview', …, location: Routes.workspaceOverview)`) and the
  // branch roots (`drawer-tab-<n>`).
  final destinations = _read('lib/app/shell/shell_destinations.dart');
  for (final m in RegExp(
    r"ShellNav\(\s*'(\w+)',[^)]*?location:\s*Routes\.(\w+)",
  ).allMatches(destinations)) {
    if (routes.constants[m.group(2)] case final path?) {
      (menu['drawer-nav-${m.group(1)}'] ??= {}).add(path);
    }
  }
  for (final (i, root) in roots.indexed) {
    (menu['drawer-tab-$i'] ??= {}).add(root);
  }
  // A group a route is placed on as a whole: the reports, whose entries open the one reports page by section.
  final reporting = RegExp(r'List<DrawerEntry> reporting\(')
      .firstMatch(_read('lib/app/shell/shell_drawer_entries.dart'));
  final groups = {
    if (reporting != null)
      'reporting': {
        for (final k in menu.keys)
          if (k.startsWith('drawer-reports-') || k == 'drawer-bi') k,
      },
  };
  final navigation = [
    for (final e in libFiles.entries)
      if (!_notNavigation.any(e.key.startsWith)) e.value,
  ];
  bool linked(String pattern) => navigation.any(
    (text) => linksTo(
      text,
      pattern,
      routeConstants: routes.constants,
      routeBuilders: routes.builders,
      names: names,
    ),
  );
  // A route that only redirects (`GoRoute(path: '/suppliers', redirect: …)`, no builder) is an old address, not a page.
  final aliases = {
    for (final f in filesWithExtension('lib/app/routes', '.dart'))
      for (final body in callBodies(f.readAsStringSync(), 'GoRoute'))
        if (!body.contains('builder:') &&
            !body.contains('Builder:') &&
            body.contains('redirect:'))
          if (RegExp(r"^\s*path:\s*'([^']+)'").firstMatch(body) case final m?)
            m.group(1)!,
  };
  String place(String? declared) => (declared ?? '').replaceAllMapped(
    RegExp(r'\$\{ShellBranch\.(\w+)\}'),
    (m) => '${branches[m.group(1)]}',
  );

  test('each landing is still a route of the table', () {
    expect(
      _landings.keys.where((p) => !routeRules.any((r) => r.pattern == p)),
      isEmpty,
      reason: 'drop a landing the table no longer has',
    );
  });

  test('the sources are read: the entries, the branches and the links', () {
    expect(menu['drawer-members'], contains('/members'));
    expect(menu['drawer-tab-3'], contains('/money'));
    expect(
      menu['drawer-setup-guide'],
      isNotEmpty,
      reason: 'the entry opens what configureWorkspaceRoute gives',
    );
    expect(linked('/members/managed'), isTrue);
    expect(
      aliases,
      contains('/suppliers'),
      reason: 'an old address that only redirects',
    );
  });

  test('every page of the business is reachable from the menu (#4673)', () {
    final desk = [
      for (final r in routeRules)
        if (r.chrome == RouteChrome.desk &&
            !aliases.contains(r.pattern) &&
            !_landings.containsKey(r.pattern))
          (
            pattern: r.pattern,
            place: r.place == null ? null : place(r.place),
            openedFrom: r.openedFrom,
          ),
    ];
    expect(
      reachProblems(desk, menu: menu, linked: linked, groups: groups),
      isEmpty,
      reason:
          'a page a person cannot reach: give it a menu entry (behind its feature and right), or a link on the '
          'page it belongs to and openedFrom: that page in route_classes.dart',
    );
  });

  group('the walk can fail, and names what failed', () {
    const menuOf = {
      'drawer-reserve': {'/reserve'},
      'drawer-settings': {'/settings'},
    };
    List<String> problems(
      List<ReachRoute> routes, {
      Set<String> links = const {},
    }) => reachProblems(routes, menu: menuOf, linked: links.contains);

    test('a page no entry opens and no page links, placed on an entry that opens another page', () {
      expect(
        problems([
          (
            pattern: '/sessions/book',
            place: 'drawer-reserve',
            openedFrom: null,
          ),
        ]),
        [
          contains(
            '/sessions/book: no menu entry opens it, and it is not reached from /reserve',
          ),
        ],
      );
    });

    test('a page linked from its place\'s page is reached; a detail through its list', () {
      expect(
        problems(
          [
            (
              pattern: '/settings/colours',
              place: 'drawer-settings',
              openedFrom: null,
            ),
            (
              pattern: '/settings/colours/:id',
              place: 'drawer-settings',
              openedFrom: null,
            ),
          ],
          links: {'/settings/colours'},
        ),
        isEmpty,
      );
    });

    test('a parent that is itself unreached reaches nothing', () {
      expect(
        problems(
          [
            (pattern: '/orphan', place: null, openedFrom: null),
            (pattern: '/orphan/child', place: null, openedFrom: '/orphan'),
          ],
          links: {'/orphan/child'},
        ),
        hasLength(2),
      );
    });

    test('a cycle of parents reaches nothing', () {
      expect(
        problems(
          [
            (pattern: '/a', place: null, openedFrom: '/b'),
            (pattern: '/b', place: null, openedFrom: '/a'),
          ],
          links: {'/a', '/b'},
        ),
        hasLength(2),
      );
    });

    test('a page the menu opens is placed on an entry that opens it', () {
      expect(
        problems([
          (pattern: '/reserve', place: 'drawer-settings', openedFrom: null),
        ]),
        [
          contains(
            '/reserve: placed on drawer-settings, but the menu opens it from drawer-reserve',
          ),
        ],
      );
    });

    test(
      'a link is a literal, a Routes constant or builder, or a named constant',
      () {
        const constants = {'colours': '/settings/colours'};
        const builders = {'stockWhere': '/stock/where/'};
        const names = {'wizardRoute': '/wizard'};
        bool links(String text, String pattern) => linksTo(
          text,
          pattern,
          routeConstants: constants,
          routeBuilders: builders,
          names: names,
        );
        expect(links("go('/settings/colours')", '/settings/colours'), isTrue);
        expect(links('go(Routes.colours)', '/settings/colours'), isTrue);
        expect(
          links('push(Routes.stockWhere(id))', '/stock/where/:itemId'),
          isTrue,
        );
        expect(
          links("go('/stock/where/\$id')", '/stock/where/:itemId'),
          isTrue,
        );
        expect(links('go(wizardRoute)', '/wizard'), isTrue);
        expect(links("go('/settings')", '/settings/colours'), isFalse);
      },
    );
  });
}
