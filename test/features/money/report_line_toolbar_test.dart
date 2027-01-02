// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3970 — the toolbar of a selected line of the report editor: its six
// buttons (move up, move down, fields, move to another band, delete, done)
// are targets of the kit's minimum size ON SCREEN, whether the page is drawn
// at its own size or shrunk to fit beside the preview, and the row stays
// within the page's width. The page's lines themselves are the document drawn
// at scale and keep its size: they are reached by the keyboard as table rows
// are — Tab to a line, Enter selects it, Tab reaches its toolbar.
import 'package:deskilo/core/ui/kit/kit_metrics.dart';
import 'package:deskilo/features/money/presentation/widgets/report_page_style.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/mock_providers.dart';
import '../../ux/experience_guards.dart';

const _band = 'visual-header';
const _buttons = ['up', 'down', 'fields', 'moveto', 'delete', 'done'];

Future<void> _open(WidgetTester tester, Size size) async {
  SharedPreferences.setMockInitialValues({});
  final features = WorkspaceFeature.values.toSet();
  await pumpRoute(
    tester,
    '/report-editor',
    size: size,
    overrides: [
      ...standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: {for (final f in features) f.name: true},
        ),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(features),
    ],
  );
  // The default layout (an empty page takes it without asking).
  await tester.ensureVisible(
    find.byKey(const ValueKey('invoice-template-reset')),
  );
  await tester.tap(find.byKey(const ValueKey('invoice-template-reset')));
  await tester.pumpAndSettle();
}

/// The scale the page is drawn at.
double _scale(WidgetTester tester) =>
    tester.widget<ReportPageScale>(find.byType(ReportPageScale).first).scale;

/// Whether the keyboard is on (or inside) the widget keyed [key].
bool _focusedIn(String key) {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null || !context.mounted) return false;
  var inside = false;
  context.visitAncestorElements((e) {
    inside = e.widget.key == ValueKey(key);
    return !inside;
  });
  return inside;
}

Future<bool> _tabTo(WidgetTester tester, String key, {int limit = 400}) async {
  for (var i = 0; i < limit; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    if (_focusedIn(key)) return true;
  }
  return false;
}

void main() {
  final scales = <double>[];

  for (final size in const [
    Size(1920, 1080),
    Size(1440, 900),
    Size(1024, 768),
  ]) {
    testWidgets('at ${size.width.toInt()} a selected line\'s buttons are '
        '48 dp on screen and stay within the page', (tester) async {
      await _open(tester, size);
      await tester.ensureVisible(find.byKey(const ValueKey('$_band-line-0')));
      await tester.tap(find.byKey(const ValueKey('$_band-line-0')));
      await tester.pumpAndSettle();
      scales.add(_scale(tester));
      final page = tester.getRect(find.byType(ReportPageScale).first);
      for (final name in _buttons) {
        final button = find.byKey(ValueKey('$_band-$name-0'));
        if (button.evaluate().isEmpty) continue; // fields: a line with text
        final rect = tester.getRect(button);
        expect(
          rect.width,
          greaterThanOrEqualTo(KitMetrics.minTarget - .01),
          reason: '$name wide on screen',
        );
        expect(
          rect.height,
          greaterThanOrEqualTo(KitMetrics.minTarget - .01),
          reason: '$name high on screen',
        );
        expect(
          rect.right,
          lessThanOrEqualTo(page.right + .01),
          reason: '$name within the page',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }

  test('the sizes above drew the page both at its own size and shrunk', () {
    expect(scales, contains(1.0));
    expect(scales.any((s) => s < 1), isTrue, reason: '$scales');
  });

  testWidgets('by the keyboard alone: Tab to a line, Enter selects it, Tab '
      'reaches its toolbar', (tester) async {
    await _open(tester, const Size(1440, 900));
    expect(await _tabTo(tester, '$_band-line-0'), isTrue, reason: 'a line');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('$_band-up-0')), findsOneWidget);
    expect(_focusedIn('$_band-field-0'), isTrue, reason: 'the line that was chosen has the keyboard');
    expect(
      // The first line cannot go up: that arrow is off and takes no focus.
      await _tabTo(tester, '$_band-insert-0', limit: 20),
      isTrue,
      reason: 'its toolbar',
    );
  });

  testWidgets('Tab goes through a band of two columns in the order of the document, there and back, each line once', (
    tester,
  ) async {
    await _open(tester, const Size(1440, 900));
    final lines = _linesOf(tester);
    final right = _rightColumnLine(tester, lines);
    final selected = find.byKey(ValueKey('$_columns-line-$right'));
    await tester.ensureVisible(selected);
    await tester.pump();
    await tester.tap(selected);
    await tester.pumpAndSettle();
    // the tools of the band come first, a selected line is its field and then its toolbar, the button that adds a line last
    final expected = [
      'tools',
      for (final line in lines) ...line == right ? ['field $line', 'toolbar $line'] : ['line $line'],
      'add',
    ];
    expect(await _placesOf(tester, back: false), expected);
    expect(await _placesOf(tester, back: true), expected.reversed);
  });
}

/// A band whose default design has two columns.
const _columns = 'visual-body';

/// The numbers of the lines of [_columns] as they are drawn, the marks of the columns among them, in their order.
List<int> _linesOf(WidgetTester tester) =>
    {
      for (final e in find.byType(InkWell).evaluate())
        if (e.widget.key case ValueKey(value: final String key) when key.startsWith('$_columns-line-'))
          int.parse(key.split('-').last),
    }.toList()
      ..sort();

/// The second line of the right column: it starts further right than the first line of the band, and so does the line
/// before it.
int _rightColumnLine(WidgetTester tester, List<int> lines) {
  double left(int line) => tester.getTopLeft(find.byKey(ValueKey('$_columns-line-$line'))).dx;
  // the handle between the columns stands further right too, so the line looked for is the second behind it
  final first = lines.indexWhere((line) => left(line) > left(lines.first) + 1);
  expect(first, greaterThan(0), reason: 'the band has two columns');
  return lines[first + 2];
}

/// What the keyboard is on in [_columns], in words; null outside the band.
String? _placeInColumns() {
  final context = FocusManager.instance.primaryFocus?.context;
  if (context == null || !context.mounted) return null;
  final part = RegExp('^$_columns-(token|line|add|[a-z]+)(?:-(\\d+))?');
  String? place;
  context.visitAncestorElements((e) {
    if (e.widget.key case ValueKey(value: final String key)) {
      place = switch (part.firstMatch(key)) {
        null => null,
        final m => switch (m.group(1)!) {
          'token' || 'palette' => 'tools',
          'add' => 'add',
          'drop' => null,
          final name && ('line' || 'field') => '$name ${m.group(2)}',
          _ => 'toolbar ${m.group(2)}',
        },
      };
    }
    return place == null;
  });
  return place;
}

/// The places Tab (or, [back], Shift+Tab) comes to from entering [_columns] until it leaves the band, the stops of one
/// place taken as one.
Future<List<String>> _placesOf(WidgetTester tester, {required bool back}) async {
  Future<String?> step() async {
    if (back) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    if (back) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pump();
    return _placeInColumns();
  }

  // out of the band first, wherever the keyboard stands, then to its first place
  for (var i = 0; i < 400 && _placeInColumns() != null; i++) {
    await step();
  }
  String? place;
  for (var i = 0; i < 400 && place == null; i++) {
    place = await step();
  }
  final places = <String>[];
  for (var i = 0; i < 400 && place != null; i++) {
    if (places.lastOrNull != place) places.add(place);
    place = await step();
  }
  return places;
}
