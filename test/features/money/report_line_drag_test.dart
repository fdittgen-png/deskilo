// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Dragging a line of the page designer: the line under the finger is the
// line that moves, to the place it is dropped on, in any band; a move that
// would part a loop, a condition or a column group is not offered.
import 'package:deskilo/core/ui/kit/choice_menu.dart';
import 'package:deskilo/core/ui/kit/kit_metrics.dart';
import 'package:deskilo/features/money/presentation/widgets/report_page_designer.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The three bands of the page under test.
class _Bands {
  _Bands(String header, String body, String footer)
      : header = TextEditingController(text: header),
        body = TextEditingController(text: body),
        footer = TextEditingController(text: footer);

  final TextEditingController header;
  final TextEditingController body;
  final TextEditingController footer;
}

/// Shows the designer on a wide sheet, so that a point on the page is a dp.
Future<_Bands> _pump(WidgetTester tester, {String header = '', String body = '', String footer = '', double width = 1000}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = Size(width, 1600);
  addTearDown(tester.view.reset);
  final bands = _Bands(header, body, footer);
  await tester.pumpWidget(ProviderScope(
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SingleChildScrollView(
          child: ReportPageDesigner(
            header: bands.header,
            body: bands.body,
            footer: bands.footer,
            headerLabel: 'Header',
            bodyLabel: 'Body',
            footerLabel: 'Footer',
            editorKeyPrefix: 'line-drag',
            previewData: () => const {},
          ),
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return bands;
}

/// The widget keyed [key].
Finder _at(String key) => find.byKey(ValueKey(key));

/// Whether the place keyed [key] is lit: its upper edge is drawn.
bool _lit(WidgetTester tester, String key) => tester
    .widgetList<DecoratedBox>(find.descendant(of: _at(key), matching: find.byType(DecoratedBox)))
    .map((box) => box.decoration)
    .whereType<BoxDecoration>()
    .any((d) => d.border is Border && (d.border! as Border).top.width == 2);

/// Takes the line keyed [line] and holds it over [place]; answers the
/// finger, still down. The place is read once the drag has begun: the page
/// opens its places to drop then.
Future<TestGesture> _hold(WidgetTester tester, String line, String place) async {
  final gesture = await tester.startGesture(tester.getCenter(_at(line)));
  await tester.pump(const Duration(milliseconds: 700));
  await tester.pump();
  await gesture.moveTo(tester.getCenter(_at(place)));
  await tester.pump();
  return gesture;
}

/// Drags the line keyed [line] onto [place].
Future<void> _drag(WidgetTester tester, String line, String place) async {
  final gesture = await _hold(tester, line, place);
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a header line dropped on a body line leaves the header and stands before it', (tester) async {
    final bands = await _pump(tester, header: 'h0\nh1\nh2\nh3', body: 'b0\nb1\nb2\nb3', footer: 'f0');
    await _drag(tester, 'visual-header-line-2', 'visual-body-drop-2');
    expect(tester.takeException(), isNull);
    expect(bands.header.text, 'h0\nh1\nh3');
    expect(bands.body.text, 'b0\nb1\nh2\nb2\nb3');
    expect(bands.footer.text, 'f0');
  });

  testWidgets('the fourth header line lands in a body of one line', (tester) async {
    final bands = await _pump(tester, header: 'h0\nh1\nh2\nh3', body: 'b0');
    await _drag(tester, 'visual-header-line-3', 'visual-body-drop-0');
    expect(tester.takeException(), isNull);
    expect(bands.header.text, 'h0\nh1\nh2');
    expect(bands.body.text, 'h3\nb0');
  });

  testWidgets('each band has a place to drop at its end, and an empty one too', (tester) async {
    final bands = await _pump(tester, header: 'h0\nh1\nh2', body: 'b0\nb1');
    await _drag(tester, 'visual-header-line-0', 'visual-header-drop-end');
    expect(bands.header.text, 'h1\nh2\nh0');
    await _drag(tester, 'visual-header-line-0', 'visual-body-drop-end');
    expect(bands.header.text, 'h2\nh0');
    expect(bands.body.text, 'b0\nb1\nh1');
    await _drag(tester, 'visual-body-line-0', 'visual-footer-drop-end');
    expect(bands.body.text, 'b1\nh1');
    expect(bands.footer.text, 'b0');
  });

  testWidgets('while a line is dragged the last place is a target of the kit size, on a phone too', (tester) async {
    for (final width in [1000.0, 360.0]) {
      final bands = await _pump(tester, header: 'h0\nh1', width: width);
      final gesture = await _hold(tester, 'visual-header-line-0', 'visual-footer-drop-end');
      for (final band in ['header', 'body', 'footer']) {
        expect(tester.getRect(_at('visual-$band-drop-end')).height, greaterThanOrEqualTo(KitMetrics.minTarget - .01),
            reason: '$band at $width');
      }
      expect(_lit(tester, 'visual-footer-drop-end'), isTrue);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(bands.footer.text, 'h0');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a drop that would part a loop does not light the place and changes nothing', (tester) async {
    const loop = 'b0\n{% for l in lines %}\nrow\n{% endfor %}\nb4';
    final bands = await _pump(tester, header: 'h0', body: loop);
    for (final (line, place) in [
      ('visual-body-line-3', 'visual-body-drop-0'),
      ('visual-body-line-1', 'visual-body-drop-end'),
      ('visual-body-line-3', 'visual-header-drop-0'),
      ('visual-body-line-1', 'visual-footer-drop-end'),
    ]) {
      final gesture = await _hold(tester, line, place);
      expect(_lit(tester, place), isFalse, reason: '$line on $place');
      await gesture.up();
      await tester.pumpAndSettle();
      expect(bands.body.text, loop, reason: '$line on $place');
      expect(bands.header.text, 'h0');
      expect(bands.footer.text, isEmpty);
    }
    // after a refusal the next drag works
    await _drag(tester, 'visual-body-line-4', 'visual-body-drop-2');
    expect(bands.body.text, 'b0\n{% for l in lines %}\nb4\nrow\n{% endfor %}');
  });

  testWidgets('the arrows and Move to are off where they would part a pair', (tester) async {
    final bands = await _pump(tester, body: '{% if x %}\nrow\n{% endif %}\nb3');
    bool arrow(String name) => tester.widget<IconButton>(_at('visual-body-$name')).onPressed != null;
    bool moveTo(int line) => tester.widget<ChoiceMenuButton<String>>(_at('visual-body-moveto-$line')).enabled;

    await tester.tap(_at('visual-body-line-0'));
    await tester.pumpAndSettle();
    expect(arrow('up-0'), isFalse, reason: 'the first line has nowhere to go');
    expect(arrow('down-0'), isTrue);
    expect(moveTo(0), isFalse);
    await tester.tap(_at('visual-body-down-0'));
    await tester.pumpAndSettle();
    expect(bands.body.text, 'row\n{% if x %}\n{% endif %}\nb3');
    expect(arrow('down-1'), isFalse, reason: 'the start would pass its end');

    await tester.tap(_at('visual-body-line-3'));
    await tester.pumpAndSettle();
    expect(arrow('down-3'), isFalse, reason: 'the last line has nowhere to go');
    expect(arrow('up-3'), isTrue);
    expect(moveTo(3), isTrue);
    await tester.tap(_at('visual-body-moveto-3'));
    await tester.pumpAndSettle();
    await tester.tap(_at('visual-body-moveto-3-footer'));
    await tester.pumpAndSettle();
    expect(bands.footer.text, 'b3');
    expect(bands.body.text, 'row\n{% if x %}\n{% endif %}');
  });
}
