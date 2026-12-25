// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Start from" of the creation wizard: the plans as pictures in the page's own scroll, the empty plan first and chosen
// until the person picks another, at every width and text size, by mouse, keyboard and screen reader.
import 'dart:async';

import 'package:deskilo/features/plan/presentation/widgets/setup_plan_thumbnail.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/screens/template_detail_screen.dart';
import 'package:deskilo/features/workspace/presentation/widgets/start_plan_card.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_picker.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/onboarding_flow.dart';
import '../../helpers/which_me.dart';

const _empty = ValueKey('template-empty');
const _showAll = ValueKey('template-picker-show-all');

/// A plan somebody saved, with no geometry.
WorkspaceTemplate _plan(String key, {TemplateVisibility visibility = TemplateVisibility.public}) =>
    WorkspaceTemplate(id: 'id-$key', key: key, name: 'Plan $key', visibility: visibility);

/// The French association's plan as the server names it, without its geometry.
const _association = WorkspaceTemplate(
  id: 'tpl-fr',
  key: 'association_fr',
  name: 'Association de coworking (France)',
  description: 'Pour une association',
  visibility: TemplateVisibility.builtin,
);

/// A list of plans that never arrives.
class _Pending extends FakeWorkspaceRepository {
  @override
  Future<List<WorkspaceTemplate>> fetchWorkspaceTemplates() => Completer<List<WorkspaceTemplate>>().future;
}

/// A list of plans that cannot be read.
class _Unreadable extends FakeWorkspaceRepository {
  @override
  Future<List<WorkspaceTemplate>> fetchWorkspaceTemplates() async => throw Exception('offline');
}

/// Shows the picker on a scrolling page and keeps what is chosen, as the wizard does; answers the choices made.
Future<List<String?>> _pump(
  WidgetTester tester, {
  FakeWorkspaceRepository? repo,
  Size size = const Size(1440, 1000),
  double text = 1,
  String locale = 'en',
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final chosen = <String?>[];
  String? selected;
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [...standardTestOverrides(workspace: repo ?? FakeWorkspaceRepository()), newMe(), kindsOfServer],
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) =>
                  TemplatePicker(selectedId: selected, onChanged: (id) => setState(() => chosen.add(selected = id))),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return chosen;
}

/// The keys of the plans on offer, in reading order, '' for the empty plan.
List<String> _offered(WidgetTester tester) => [
  for (final card in tester.widgetList<StartPlanCard>(find.byType(StartPlanCard))) card.template?.key ?? '',
];

void main() {
  testWidgets('the empty plan comes first and is the one chosen', (tester) async {
    final repo = await pumpWithoutWorkspace(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await pressKey(tester, 'business-kind-coworking');
    await pressKey(tester, 'wizard-next');
    await pressKey(tester, 'wizard-next');

    expect(_offered(tester), ['', 'tiny']);
    final cards = tester.widgetList<StartPlanCard>(find.byType(StartPlanCard)).toList();
    expect([for (final c in cards) c.selected], [true, false]);
    expect(find.text('Empty plan'), findsOneWidget);
    expect(find.text('You draw your rooms and desks yourself, or add them later.'), findsOneWidget);
    expect(find.byKey(const ValueKey('template-search')), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('onboarding-confirm-template')), findsNothing, reason: 'no plan was chosen');
    await tester.tap(find.text('Create workspace'));
    await tester.pumpAndSettle();
    expect(repo.createRequests.single.templateId, isNull, reason: 'nobody gets desks they did not ask for');
  });

  testWidgets('a card shows the drawn plan, its name and what it holds; the picture is named', (tester) async {
    final semantics = tester.ensureSemantics();
    final repo = FakeWorkspaceRepository()..templates.add(_plan('undrawn'));
    final chosen = await _pump(tester, repo: repo);
    expect(find.byType(SetupPlanThumbnail), findsOneWidget, reason: 'a plan without geometry has no picture');
    expect(find.text('2 floors, 4 desks, 8 seats'), findsOneWidget);
    expect(find.text('Plan undrawn'), findsOneWidget);
    expect(find.text('Without a floor plan'), findsOneWidget);
    expect(find.textContaining('0 floors'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('Plan of A tiny space: 2 floors, 4 desks, 8 seats')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('template-tiny')));
    await tester.pump();
    expect(chosen, ['tpl-tiny']);
    expect(find.byIcon(Icons.check_circle), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('"See what is in it" opens the plan without choosing it', (tester) async {
    final chosen = await _pump(tester);
    expect(find.text('See what is in it'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('template-details-tiny')));
    await tester.pumpAndSettle();
    expect(find.byType(TemplateDetailScreen), findsOneWidget);
    expect(chosen, isEmpty);
  });

  for (final (length, lines) in [('two sentences', 3), ('far more than fits', 3), ('One line', 1)]) {
    testWidgets('on a phone a description wraps, to three lines at most: $length', (tester) async {
      final repo = FakeWorkspaceRepository();
      repo.templates
        ..clear()
        ..add(
          WorkspaceTemplate(
            id: 'id-long',
            key: 'long',
            name: 'Long',
            visibility: TemplateVisibility.public,
            description: switch (length) {
              'two sentences' => 'Two rooms and a kitchen with six desks. Every seat is booked by the half day.',
              'far more than fits' => 'Two rooms and a kitchen with six desks. ' * 9,
              _ => length,
            },
          ),
        );
      await _pump(tester, repo: repo, size: const Size(390, 900));
      final card = find.byKey(const ValueKey('template-long'));
      final description = tester.renderObject<RenderParagraph>(
        find.descendant(of: card, matching: find.byType(RichText)).last,
      );
      final line = description.getFullHeightForCaret(const TextPosition(offset: 0));
      expect((description.size.height / line).round(), lines);
      expect(description.didExceedMaxLines, length == 'far more than fits');
    });
  }

  for (final (locale, tiny, association) in [
    ('de', 'Ein kleiner Raum', 'Coworking-Verein (Frankreich)'),
    ('fr', 'Un petit espace', 'Association de coworking (France)'),
  ]) {
    testWidgets('the built-in plans speak the language of the reader: $locale', (tester) async {
      await _pump(tester, locale: locale, repo: FakeWorkspaceRepository()..templates.add(_association));
      expect(find.text(tiny), findsOneWidget);
      expect(find.text(association), findsOneWidget);
      expect(find.text('A tiny space'), findsNothing);
      expect(find.text('Pour une association'), findsNothing);
    });
  }

  testWidgets('built-in plans, then the own ones, then the shared and public ones, each by name', (tester) async {
    final repo = FakeWorkspaceRepository();
    repo.templates.addAll([
      _plan('b_public'),
      _plan('c_shared', visibility: TemplateVisibility.shared),
      _plan('z_own', visibility: TemplateVisibility.private),
      _plan('a_public'),
      _plan('unknown_builtin', visibility: TemplateVisibility.builtin),
    ]);
    await _pump(tester, repo: repo);
    expect(_offered(tester), ['', 'tiny', 'unknown_builtin', 'z_own', 'a_public', 'b_public', 'c_shared']);
    expect(find.text('Plan unknown_builtin'), findsOneWidget, reason: 'an unknown key keeps the stored words');
  });

  testWidgets('more than nine plans: the first nine, and one button for the rest in place', (tester) async {
    final repo = FakeWorkspaceRepository();
    repo.templates.addAll([for (var i = 10; i < 21; i++) _plan('p$i')]);
    final chosen = await _pump(tester, repo: repo);
    expect(_offered(tester), hasLength(10), reason: 'the empty plan and nine');
    await tester.ensureVisible(find.byKey(_showAll));
    expect(find.text('Show all plans (12)'), findsOneWidget);
    await tester.tap(find.byKey(_showAll));
    await tester.pump();
    expect(_offered(tester), hasLength(13));
    expect(find.byKey(_showAll), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('template-p20')));
    await tester.tap(find.byKey(const ValueKey('template-p20')));
    expect(chosen, ['id-p20']);
  });

  testWidgets('exactly nine plans need no button', (tester) async {
    final repo = FakeWorkspaceRepository();
    repo.templates.addAll([for (var i = 0; i < 8; i++) _plan('p$i')]);
    await _pump(tester, repo: repo);
    expect(_offered(tester), hasLength(10));
    expect(find.byKey(_showAll), findsNothing);
  });

  for (final (name, repo, key) in [
    ('while the list loads', _Pending.new, 'template-picker-loading'),
    ('when the list cannot be read', _Unreadable.new, 'template-picker-failed'),
  ]) {
    testWidgets('$name the empty plan stays on offer', (tester) async {
      final chosen = await _pump(tester, repo: repo());
      final state = find.byKey(ValueKey(key));
      expect(state, findsOneWidget);
      expect(tester.getTopLeft(state).dy, greaterThan(tester.getBottomLeft(find.byKey(_empty)).dy));
      await tester.tap(find.byKey(_empty));
      expect(chosen, [null]);
    });
  }

  testWidgets('the keyboard reaches every card and Space chooses it', (tester) async {
    final repo = FakeWorkspaceRepository()..templates.add(_plan('other'));
    final chosen = await _pump(tester, repo: repo);
    // The empty plan has the focus; then the built-in plan, its details, the other plan.
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(chosen, [null]);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(chosen, [null, 'tpl-tiny']);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.space);
    await tester.pump();
    expect(chosen.last, 'id-other');
  });

  testWidgets('a screen reader hears one group of choices, one of them chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await _pump(tester);
    SemanticsNode card(ValueKey<String> key) => tester.getSemantics(find.byKey(key));
    expect(card(_empty), isSemantics(isInMutuallyExclusiveGroup: true, isChecked: true, hasTapAction: true));
    expect(
      card(const ValueKey('template-tiny')),
      isSemantics(isInMutuallyExclusiveGroup: true, isChecked: false, hasTapAction: true),
    );
    SemanticsNode? group = card(_empty).parent;
    while (group != null && group.role != SemanticsRole.radioGroup) {
      group = group.parent;
    }
    expect(group?.label, 'Start from');
    semantics.dispose();
  });

  for (final (width, columns) in [(390.0, 1), (768.0, 2), (1440.0, 3)]) {
    for (final text in [1.0, 2.0]) {
      testWidgets('${width.toInt()} px, text ${text.toInt()}x: $columns side by side, nothing cut', (tester) async {
        final repo = FakeWorkspaceRepository();
        repo.templates.addAll([_association, for (var i = 0; i < 4; i++) _plan('p$i')]);
        await _pump(tester, repo: repo, size: Size(width, 800), text: text);
        expect(tester.takeException(), isNull);
        final tops = [
          for (final e in find.byType(StartPlanCard).evaluate()) tester.getTopLeft(find.byWidget(e.widget)).dy,
        ];
        expect(tops.where((y) => y == tops.first), hasLength(columns));
      });
    }
  }
}
