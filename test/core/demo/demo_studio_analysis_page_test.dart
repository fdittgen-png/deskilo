// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The analysis of Studio Brighton as a visitor of the Demo opens it: the studio revealed by its link, selected as the
// space switcher selects it, and the page reached through the app's own router. Nothing here replaces the workspace or
// the member; somebody with fewer rights is a teacher of the studio whose role lacks them.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_facts.dart' show demoStudioDaliaMemberId;
import 'package:deskilo/core/demo/seed/demo_studio_class_worth.dart';
import 'package:deskilo/core/demo/seed/demo_studio_history_money.dart';
import 'package:deskilo/features/workspace/domain/bi_batch.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/kpi_contract.dart';
import 'package:deskilo/features/workspace/domain/kpi_session_sales.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/presentation/widgets/bi_module_section.dart' show biMoneyCell;
import 'package:deskilo/features/workspace/providers/kpi_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// The three amounts of the classes, and the eight figures: how full the classes were, and what they brought in.
const _amounts = [salesInvoicedKpiId, salesReceivedKpiId, sessionsValueKpiId];
const _figures = [...heldKpiIds, ..._amounts];

/// The two teachers of the studio, by the names its pages show.
const _teachers = ['Emil Brandt', 'Dalia Okafor'];

Finder _key(String k) => find.byKey(ValueKey(k));

/// The card of the figure [id] on the page, and [inner] on it.
Finder _card(String id, Finder inner) => find.descendant(of: _key('bi-module-$id'), matching: inner);

/// The Demo with the studio its link reveals, seen by its owner; with [missing], by the teacher Dalia, whose role there
/// has every right but these.
DemoFixture _visit({Set<WorkspacePermission> missing = const {}}) {
  final fixture = DemoFixture.build()..revealStudio()..becomePersona(DemoPersona.owner);
  if (missing.isEmpty) return fixture;
  final all = fixture.workspaces.workspaces;
  final i = all.indexWhere((w) => w.id == demoStudioSpaceId);
  all[i] = all[i].copyWith(
    rolePermissions: {
      'member': [for (final p in WorkspacePermission.values) if (!missing.contains(p)) p.wireName],
    },
  );
  final people = fixture.space(DemoSpaceKey.studio).workspaces;
  // whoever acts keeps looking at the studio when one of its stores is seeded later
  fixture.actor.memberId = demoStudioDaliaMemberId;
  final owner = people.myMember;
  people.myMember = people.otherMembers.singleWhere((m) => m.id == demoStudioDaliaMemberId);
  people.otherMembers
    ..remove(people.myMember)
    ..add(owner);
  fixture.workspaces.extraMyMemberships
    ..removeWhere((m) => m.workspaceId == demoStudioSpaceId)
    ..add(people.myMember);
  return fixture;
}

/// Starts the Demo of [fixture] in a window of [size], selects the studio and opens the analysis at [address].
Future<ProviderContainer> _open(
  WidgetTester tester,
  DemoFixture fixture,
  Map<String, String> address, {
  Size size = const Size(1440, 900),
  double text = 1,
  List<Override> more = const [],
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(ProviderScope(overrides: [...demoOverrides(fixture), ...more], child: const DeskiloApp()));
  await tester.pumpAndSettle();
  final demo = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  await demo.read(activeWorkspaceIdProvider.notifier).select(demoStudioSpaceId);
  await tester.pumpAndSettle();
  expect(demo.read(myMemberProvider).value?.workspaceId, demoStudioSpaceId, reason: 'the visitor is a member there');
  demo.read(routerProvider).go(Uri(path: '/bi', queryParameters: address).toString());
  await tester.pumpAndSettle();
  return demo;
}

/// April 2026, the last whole month of the Demo, with the cards [ids].
Map<String, String> _april(List<String> ids, {String? by}) => {'at': '2026-04', 'by': ?by, 'cards': ids.join(',')};

/// Presses Tab until the focus is inside of [target], as somebody without a mouse gets there.
Future<void> _tabTo(WidgetTester tester, Finder target) async {
  final wanted = target.evaluate().single;
  for (var i = 0; i < 200; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    var inside = false;
    FocusManager.instance.primaryFocus?.context?.visitAncestorElements((e) => !(inside = inside || e == wanted));
    if (inside) return;
  }
  fail('no Tab reaches $target');
}

/// Every word on the page of the analysis and on what it opened, without the app's own bars around it.
Iterable<String> _words(WidgetTester tester) => [
  for (final place in ['bi-page', 'bi-figure-rows'])
    for (final t in tester.widgetList<Text>(
      find.descendant(of: find.byKey(ValueKey(place), skipOffstage: false), matching: find.byType(Text, skipOffstage: false)),
    ))
      t.data ?? t.textSpan?.toPlainText() ?? '',
];

/// Counts what the page asks the server's batch for, and answers nothing.
class _CountingBatch implements KpiBatchReader {
  final asked = <BiBatchRequest>[];

  @override
  Future<List<BiBatchEntry>> read(String workspaceId, List<BiBatchRequest> requests) async {
    asked.addAll(requests);
    throw const KpiForbidden();
  }
}

void main() {
  testWidgets('the owner who selected the studio reads its amounts as its books hold them', (tester) async {
    final fixture = _visit();
    await _open(tester, fixture, _april(_amounts));
    final facts = demoStudioHistoryOf(fixture.space(DemoSpaceKey.studio).money)!;
    bool april(DateTime? day) => day != null && day.year == 2026 && day.month == 4;
    int sum(Iterable<int> all) => all.fold(0, (a, b) => a + b);
    final held = {for (final c in facts.classes) c.id: c.day};
    final expected = {
      salesInvoicedKpiId: sum([for (final i in facts.invoices) if (april(i.issuedOn)) i.totalMinor]),
      salesReceivedKpiId: sum([for (final i in facts.invoices) if (april(i.paidOn)) i.totalMinor]),
      sessionsValueKpiId: sum([for (final s in demoStudioSalesShared(facts).shares) if (april(held[s.classId])) s.minor]),
    };
    for (final MapEntry(key: id, value: minor) in expected.entries) {
      expect(minor, isPositive, reason: id);
      expect(_card(id, find.textContaining(biMoneyCell(minor, 'en', 'GBP'))), findsWidgets, reason: id);
    }
    expect(_key('bi-forbidden'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final (size, text) in [
    (const Size(390, 844), 1.0),
    (const Size(768, 1024), 1.0),
    (const Size(1440, 900), 1.0),
    (const Size(390, 844), 2.0),
    (const Size(1440, 900), 2.0),
  ]) {
    testWidgets('the eight figures and their rows, ${size.width.toInt()} px, text at ${(text * 100).toInt()} %', (tester) async {
      await _open(tester, _visit(), _april(_figures), size: size, text: text);
      for (final id in _figures) {
        final open = _key('bi-session-rows-$id');
        await tester.scrollUntilVisible(open, 300, scrollable: find.byType(Scrollable).hitTestable().first);
        await tester.ensureVisible(open);
        await tester.pumpAndSettle();
        expect(_card(id, _key('bi-value')), findsOneWidget, reason: id);
        await tester.tap(open);
        await tester.pumpAndSettle();
        expect(find.descendant(of: _key('bi-figure-rows'), matching: _key('session-row-0')), findsOneWidget, reason: id);
        expect(tester.takeException(), isNull, reason: id);
        Navigator.of(tester.element(_key('bi-figure-rows'))).pop();
        await tester.pumpAndSettle();
      }
    });
  }

  testWidgets('a figure and one of its rows are reached and opened by the keyboard', (tester) async {
    final demo = await _open(tester, _visit(), _april(const [fillRateKpiId]));
    await _tabTo(tester, _key('bi-figure-open'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(_key('bi-figure-rows'), findsOneWidget);
    await _tabTo(tester, _key('session-row-0'));
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect('${demo.read(routerProvider).state.uri}', startsWith('/sessions/'));
  });

  testWidgets('who may not see finances gets no amount, and none is asked for', (tester) async {
    final batch = _CountingBatch();
    await _open(
      tester,
      _visit(missing: const {WorkspacePermission.viewFinances}),
      _april(_figures),
      more: [biBatchReaderProvider.overrideWithValue(batch)],
    );
    expect(_key('bi-module-$fillRateKpiId'), findsOneWidget, reason: 'the other figures stay');
    for (final id in _amounts) {
      expect(_key('bi-module-$id'), findsNothing, reason: id);
    }
    expect(_words(tester).where((w) => w.contains(RegExp('[£€]'))), isEmpty);
    final asked = {for (final r in batch.asked) r.metricId};
    expect(asked, contains(fillRateKpiId), reason: 'the batch is what the page reads from');
    expect(asked.intersection(_amounts.toSet()), isEmpty);
  });

  testWidgets('who may not see people reads the figures without a teacher', (tester) async {
    await _open(tester, _visit(missing: const {WorkspacePermission.viewPersonalData}), _april(const [fillRateKpiId]));
    await tester.ensureVisible(_key('bi-session-rows-$fillRateKpiId'));
    await tester.pumpAndSettle();
    await tester.tap(_key('bi-session-rows-$fillRateKpiId'));
    await tester.pumpAndSettle();
    expect(_key('session-row-0'), findsOneWidget);
    for (final name in _teachers) {
      expect(_words(tester).where((w) => w.contains(name)), isEmpty, reason: name);
    }
  });

  testWidgets('nor by asking for the figures per teacher', (tester) async {
    await _open(
      tester,
      _visit(missing: const {WorkspacePermission.viewPersonalData}),
      _april(const [fillRateKpiId], by: 'practitioner'),
    );
    for (final name in _teachers) {
      expect(_words(tester).where((w) => w.contains(name)), isEmpty, reason: name);
    }
  });
}
