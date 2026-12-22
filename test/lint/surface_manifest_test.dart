// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Every place a page opens a surface (a task, a sheet, a dialog, a menu, a picker, or a kit widget that opens one) has
// a row in test/fixtures/surface_manifest.json, and every row there still names such a place. A row maps the launch
// to the route or the surface that reaches it, that route's class, permissions and features, the record a walk seeds,
// a locale and a stable test key; where the syntax cannot say which route reaches it, the row says "unresolved" and
// why, for the walks of the flows to settle. `dart run tool/build_surface_manifest.dart` writes the manifest.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/nested_surfaces/scan.dart';
import '../../tool/surface_manifest/index.dart';
import '../../tool/surface_manifest/manifest.dart';

/// The rows of a few planted files, resolved as the generator resolves lib.
List<SurfaceRow> _rows(
  Map<String, String> sources, {
  Set<String> rules = const {'/planted', '/planted/:id'},
}) => resolveRows(
  indexSources(
    sources,
    const {'planted': '/planted'},
    rulePatterns: rules,
    isWidget: (name, _) => RegExp(r'^_?[A-Z]').hasMatch(name),
  ),
);

SurfaceRow _row(List<SurfaceRow> rows, String launcher) =>
    rows.singleWhere((r) => r.site.launcher == launcher);

const _routes = '''
List<RouteBase> plantedRoutes(RouteEnv env) => [
  GoRoute(
    path: Routes.planted,
    redirect: env.guard(const RouteAccess(permission: WorkspacePermission.manageBilling, features: [WorkspaceFeature.purchases])),
    builder: (context, state) => const PlantedPage(),
    routes: [GoRoute(path: ':id', builder: (context, state) => PlantedRecord(id: state.pathParameters['id']!))],
  ),
];
''';

void main() {
  group('the resolution', () {
    test('a launch in the state of a page a route builds has that route for its parent', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_page.dart': '''
class PlantedPage extends StatefulWidget { State<PlantedPage> createState() => _PlantedPageState(); }
class _PlantedPageState extends State<PlantedPage> {
  void _ask() => showAppDialog<bool>(context: context, builder: (_) => const PlantedQuestion());
  Widget build(BuildContext context) => FilledButton(onPressed: _ask, child: const Text('x'));
}
''',
      });
      final row = _row(rows, 'showAppDialog');
      expect(
        row.key,
        'lib/features/planted/planted_page.dart::_PlantedPageState._ask::showAppDialog>PlantedQuestion',
      );
      expect(row.parents, ['/planted']);
      expect(row.trigger, 'onPressed');
      expect(
        row.toJson()['testKey'],
        startsWith('surface.features.planted.planted_page.'),
      );
    });

    test('a child route joins its parent path, and a route says its class, permissions, features and seed', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_record.dart': '''
class PlantedRecord extends StatelessWidget {
  Widget build(BuildContext context) => IconButton(onPressed: () => showTask<void>(context, builder: (_) => const PlantedForm()));
}
''',
      });
      final row = _row(rows, 'showTask');
      expect(row.parents, ['/planted/:id']);
      expect(row.trigger, 'onPressed');
      final facts = routeFacts(
        '/planted/:id',
        [
          RouteNode(path: '/planted/:id', shell: false, file: 'x')
            ..features.add('purchases'),
        ],
        {'/planted/:id': 'workspace'},
        [
          ('/planted/:id', {'viewFinances'}),
        ],
      );
      expect(facts.routeClass, 'workspace');
      expect(facts.permissions, ['viewFinances']);
      expect(facts.features, ['purchases']);
      expect(facts.seed, 'a record for :id');
      expect(
        routeFacts('/gone', const [], const {}, const []).routeClass,
        startsWith('unresolved'),
      );
    });

    test('a launch inside another surface is nested in it, and so is one in a widget only that surface builds', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_page.dart': '''
class PlantedPage extends StatelessWidget {
  Widget build(BuildContext context) => TextButton(onPressed: () => showTask<void>(context, builder: (_) => const PlantedForm()));
}
class PlantedForm extends StatelessWidget {
  Widget build(BuildContext context) => TextButton(onPressed: () => showAppDatePicker(context: context));
}
''',
      });
      final task = _row(rows, 'showTask');
      expect(_row(rows, 'showAppDatePicker').parents, [
        'nested in ${task.key}',
      ]);
      expect(_row(rows, 'showAppDatePicker').routes, {'/planted'});
    });

    test('a kit widget of lib/core opening a picker is the kit; each place that builds it is a row', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/core/ui/planted_field.dart': '''
class PlantedField extends StatefulWidget { State<PlantedField> createState() => _PlantedFieldState(); }
class _PlantedFieldState extends State<PlantedField> {
  void _pick() => showAppDatePicker(context: context);
}
''',
        'lib/features/planted/planted_page.dart':
            'class PlantedPage { Widget build(c) => const PlantedField(); }',
      });
      expect(
        _row(rows, 'showAppDatePicker').excluded,
        contains('PlantedField'),
      );
      final field = _row(rows, 'PlantedField');
      expect(
        (field.kind, field.trigger),
        ('kit widget (PlantedField)', 'inline'),
      );
      expect(field.parents, ['/planted']);
    });

    test('a mixin and an unnamed extension carry the launches of the class they belong to', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_page.dart': '''
class PlantedPage extends StatefulWidget { State<PlantedPage> createState() => _PlantedState(); }
class _PlantedState extends State<PlantedPage> with PlantedActions {}
extension on _PlantedState { void _more() => showAppSheet<void>(context: context, builder: (_) => const Text('')); }
''',
        'lib/features/planted/planted_actions.dart': 'mixin PlantedActions { void ask() => showAppDialog<void>(context: context, builder: (_) => const Text("")); }',
      });
      expect(_row(rows, 'showAppDialog').parents, ['/planted']);
      expect(_row(rows, 'showAppSheet').parents, ['/planted']);
    });

    test('a call through an import prefix, and a provider marked for generation, lead to what they open', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_saver.dart': '''
void askPlanted(BuildContext context) => showAppDialog<void>(context: context, builder: (_) => const Text(''));
''',
        'lib/features/planted/planted_provider.dart': '''
import 'planted_saver.dart' as impl;
@Riverpod(keepAlive: true)
Saver plantedSaver(Ref ref) => Saver(impl.askPlanted);
''',
        'lib/features/planted/planted_page.dart':
            'class PlantedPage extends ConsumerWidget { Widget build(c, ref) => TextButton(onPressed: () => ref.read(plantedSaverProvider)(c)); }',
      });
      expect(_row(rows, 'showAppDialog').parents, ['/planted']);
    });

    test('a row of tabs is a site of the page that builds it, whichever way it is built', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_page.dart':
            'class PlantedPage extends StatelessWidget { Widget build(c) => AppBar(bottom: AppTabBar.bottom(tabs: const [])); }',
        'lib/features/planted/planted_record.dart':
            'class PlantedRecord extends StatelessWidget { Widget build(c) => AppTabBar(tabs: const []); }',
      });
      expect(
        {for (final r in rows) (r.kind, r.parents.single)},
        {('tabs', '/planted'), ('tabs', '/planted/:id')},
      );
    });

    test('a launch no route, shell or surface reaches is unresolved, naming where its uses end', () {
      final rows = _rows({
        'lib/features/planted/planted_hook.dart': '''
void plantedHook(BuildContext context) => showAppDialog<void>(context: context, builder: (_) => const Text(''));
final plantedRegistry = {'hook': plantedHook};
''',
      });
      expect(
        _row(rows, 'showAppDialog').unresolved,
        allOf(startsWith('unresolved: '), contains('`plantedRegistry`')),
      );
    });

    test('a shortcut opens from the keyboard; a page spec the router does not register is no route', () {
      final rows = _rows({
        'lib/app/routes/planted_routes.dart': _routes,
        'lib/features/planted/planted_page.dart': '''
final plantedDraftPage = PageSpec<int>('/planted/draft', (n) => const PlantedDraft(), fallback: '/');
class PlantedPage extends StatelessWidget {
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {SingleActivator(LogicalKeyboardKey.keyN): () => plantedDraftPage.open(context, 1)},
    child: const SizedBox(),
  );
}
class PlantedDraft extends StatelessWidget {
  Widget build(BuildContext context) => CallbackShortcuts(
    bindings: {SingleActivator(LogicalKeyboardKey.keyD): () => showAppDialog<void>(context: context, builder: (_) => const Text(''))},
    child: const SizedBox(),
  );
}
''',
      });
      final dialog = _row(rows, 'showAppDialog');
      expect(dialog.trigger, 'keyboard');
      expect(dialog.parents, ['/planted']);
    });

    test('a launch site without a row and a row without a launch site are both refused, with the way out', () {
      final problems = manifestProblems(
        ['a::f::showTask>-', 'b::g::showAppDialog>-'],
        {'b::g::showAppDialog>-', 'c'},
      );
      expect(problems, hasLength(2));
      expect(
        problems.first,
        allOf(
          startsWith('a::f::showTask>-: a launch site'),
          contains(manifestCommand),
        ),
      );
      expect(
        problems.last,
        startsWith('c: a row of the manifest with no launch site'),
      );
    });
  });

  group('the repository', () {
    final root = Directory.current.path;
    final built = buildManifest(root);

    test('every launch site has a row in the manifest, and every row a launch site', () {
      final manifest = readManifestKeys(root);
      expect(
        manifest,
        isNotNull,
        reason: 'no $manifestPath: run `$manifestCommand`',
      );
      final problems = manifestProblems(
        built.rows.map((r) => r.key),
        manifest!,
      );
      expect(problems, isEmpty, reason: problems.join('\n'));
    });

    // The counts are worked out here and not kept in the file: a total would change with every surface added, and two
    // changes that each add one would meet on that line.
    test('the manifest keeps one line per row and no totals, and its rows have the standing the sources give them', () {
      final json = jsonDecode(File('$root/$manifestPath').readAsStringSync()) as Map<String, Object?>;
      expect(json.keys, ['generatedBy', 'routes', 'surfaces']);
      final written = {'resolved': 0, 'unresolved': 0, 'excluded': 0};
      for (final row in (json['surfaces']! as List<Object?>).cast<Map<String, Object?>>()) {
        final standing = row.containsKey('excluded') ? 'excluded' : row['parent'] is String ? 'unresolved' : 'resolved';
        written[standing] = written[standing]! + 1;
      }
      final excluded = built.rows.where((r) => r.excluded != null).length;
      final unresolved = built.rows.where((r) => r.unresolved != null).length;
      expect(written, {
        'resolved': built.rows.length - excluded - unresolved,
        'unresolved': unresolved,
        'excluded': excluded,
      }, reason: 'run `$manifestCommand`');
    });

    test('every surface the nested-surfaces scan finds has a row: the two scans agree', () {
      final covered = {
        for (final r in built.rows)
          '${r.site.path}::${r.site.launcher}>${r.site.builds ?? 'inline'}',
      };
      final missing = [
        for (final s in scanNestedSurfaces(root))
          if (!covered.contains(s.key)) s.key,
      ];
      expect(missing, isEmpty, reason: missing.join('\n'));
    });

    test('a row is resolved to a parent, unresolved with its reason, or excluded with its reason', () {
      final empty = [
        for (final r in built.rows)
          if (r.excluded == null && r.unresolved == null && r.parents.isEmpty)
            r.key,
      ];
      expect(empty, isEmpty, reason: empty.join('\n'));
    });
  });
}
