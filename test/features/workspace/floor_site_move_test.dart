// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The site of a floor changes from a day on: the form asks for the day, says what stays, and the earlier sites stand below.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/ui/date_field.dart';
import 'package:deskilo/core/ui/dropdown_field.dart';
import 'package:deskilo/features/plan/domain/floor_sites.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/presentation/widgets/floor_site_move.dart';
import 'package:deskilo/features/plan/providers/floor_plan_providers.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/presentation/screens/sites_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

const _sites = [
  Site(id: 'site-1', workspaceId: 'ws-1', name: 'Main', isDefault: true),
  Site(id: 'site-2', workspaceId: 'ws-1', name: 'Annex'),
];

Finder _key(String key) => find.byKey(ValueKey(key));

/// A plan that notes each move, with one floor that moved in June, and refuses with [refusal] or fails its read when told to.
class _Floors extends FakeFloorPlanRepository {
  final moves = <(String?, DateTime?)>[];
  PostgrestException? refusal;
  int failing = 0;

  @override
  Future<void> setLevelSite(String levelId, String? siteId, {DateTime? from}) async {
    if (refusal case final refused?) throw refused;
    moves.add((siteId, from));
  }

  @override
  Future<FloorSites> fetchFloorSites(String workspaceId) async {
    if (failing > 0) {
      failing--;
      throw const PostgrestException(message: 'down');
    }
    return FloorSites(
      today: DateTime(2026, 9, 14),
      openFrom: DateTime(2026, 6),
      spans: {
        'level-1': [
          (siteId: 'site-2', name: 'Annex', from: null, to: DateTime(2026, 6, 14), takenOver: DateTime(2026, 3, 2)),
          (siteId: 'site-1', name: 'Main', from: DateTime(2026, 6, 15), to: null, takenOver: null),
        ],
      },
    );
  }
}

Future<void> _pump(WidgetTester tester, _Floors floors, {double width = 1440, double text = 1, String language = 'en', Brightness brightness = Brightness.light}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(floorPlan: floors),
        sitesProvider.overrideWith((ref) async => _sites),
        levelsProvider.overrideWith((ref) async => const [Level(id: 'level-1', workspaceId: 'ws-1', name: 'Ground', sortOrder: 0)]),
      ],
      child: MaterialApp(
        locale: Locale(language),
        theme: ThemeData(brightness: brightness),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: const SitesScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Picks [site] for the floor.
Future<void> _pick(WidgetTester tester, String site) async {
  tester.widget<AppCompactDropdown<String>>(_key('site-level-pick-level-1')).onChanged!(site);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a move asks from when, preset to today, and is sent with its day', (tester) async {
    final floors = _Floors();
    await _pump(tester, floors);
    await _pick(tester, '');
    expect(_key('floor-site-from'), findsNothing, reason: 'the site it has already asks nothing');
    await _pick(tester, 'site-2');
    final field = tester.widget<AppDateField>(_key('floor-site-from'));
    expect((field.value, field.first, field.last), (DateTime(2026, 9, 14), DateTime(2026, 6), DateTime(2026, 9, 14)));
    expect(find.textContaining('stays with the old site'), findsOneWidget);
    expect(floors.moves, isEmpty, reason: 'nothing moves before the form is saved');
    field.onChanged((date: DateTime(2026, 6, 20), problem: null));
    await tester.pumpAndSettle();
    await tester.tap(_key('floor-site-save'));
    await tester.pumpAndSettle();
    expect(floors.moves, [('site-2', DateTime(2026, 6, 20))]);
    expect(_key('floor-site-save'), findsNothing);
  });

  testWidgets('a closed day and a day ahead are refused in words, and the next try goes through', (tester) async {
    final floors = _Floors();
    await _pump(tester, floors);
    await _pick(tester, 'site-2');
    for (final (details, words) in [
      ('{"field": "day", "reason": "closed", "open_from": "2026-07-01"}', 'The first open day is Jul 1, 2026.'),
      ('{"field": "day", "reason": "ahead"}', 'A floor moves today or on a day that is over.'),
    ]) {
      floors.refusal = PostgrestException(message: 'no', code: DkCode.dkg11, details: details);
      await tester.tap(_key('floor-site-save'));
      await tester.pumpAndSettle();
      expect(find.textContaining(words), findsOneWidget);
    }
    floors.refusal = null;
    await tester.tap(_key('floor-site-save'));
    await tester.pumpAndSettle();
    expect(floors.moves, [('site-2', DateTime(2026, 9, 14))]);
  });

  testWidgets('days that cannot be read say so with a retry', (tester) async {
    await _pump(tester, _Floors()..failing = 1);
    expect(_key('sites-days-failed'), findsOneWidget);
    expect(_key('site-level-pick-level-1'), findsNothing);
    await tester.tap(find.descendant(of: _key('sites-days-failed'), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)));
    await tester.pumpAndSettle();
    expect(_key('floor-earlier-level-1'), findsOneWidget);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the earlier sites and the form fit at ${width.toInt()} px in German with twice the text size', (tester) async {
      await _pump(tester, _Floors(), width: width, text: 2, language: 'de', brightness: Brightness.dark);
      expect(find.textContaining('Annex, bis'), findsOneWidget);
      expect(find.textContaining('Bekannt seit'), findsOneWidget);
      await _pick(tester, 'site-2');
      expect(find.text('Ab wann?'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  test('the Demo keeps the days of a floor and refuses as the server does', () async {
    final plan = FakeFloorPlanRepository()
      ..siteToday = (() => DateTime(2026, 9, 14))
      ..siteOpenFrom = () => DateTime(2026, 6);
    final level = await plan.createLevel('ws-1', 'Ground', 0);
    Future<void> refuses(DateTime day, String reason) => expectLater(
      plan.setLevelSite(level.id, 'b', from: day),
      throwsA(isA<PostgrestException>().having((e) => e.details, 'details', contains(reason))),
    );
    await refuses(DateTime(2026, 9, 15), 'ahead');
    await refuses(DateTime(2026, 5, 31), '"open_from": "2026-06-01"');
    await plan.setLevelSite(level.id, 'b', from: DateTime(2026, 6, 15));
    await plan.setLevelSite(level.id, 'c', from: DateTime(2026, 7, 10));
    await plan.setLevelSite(level.id, 'd', from: DateTime(2026, 7, 10));
    final spans = (await plan.fetchFloorSites(level.workspaceId)).spans[level.id]!;
    expect([for (final s in spans) (s.siteId, s.from, s.to)], [
      (level.siteId, null, DateTime(2026, 6, 14)),
      ('b', DateTime(2026, 6, 15), DateTime(2026, 7, 9)),
      ('d', DateTime(2026, 7, 10), null),
    ]);
  });

  testWidgets('a move that fails without a reason says so and stays open, and leaving it moves nothing', (tester) async {
    await _pump(tester, _Floors());
    final moved = showFloorSiteMove(
      tester.element(find.byType(SitesScreen)),
      level: const Level(id: 'level-1', workspaceId: 'ws-1', name: 'Ground', sortOrder: 0),
      siteName: 'Annex',
      days: FloorSites(today: DateTime(2026, 9, 14)),
      wordsOf: (_, _) => null,
      move: (_) async => throw const PostgrestException(message: 'down'),
    );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(_key('floor-site-save'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('The floor was not moved. Try again.'), findsOneWidget);
    Navigator.of(tester.element(_key('floor-site-save'))).pop();
    await tester.pump(const Duration(seconds: 1));
    expect(await moved, isFalse);
  });

}
