// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which square of a picture becomes the icon: moved with the mouse, a finger or the keys, or the whole picture fitted.
import 'dart:ui' as ui;

import 'package:deskilo/core/images/emblem_bytes.dart';
import 'package:deskilo/features/workspace/presentation/widgets/picture_section_sheet.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A picture of 400 by 100: red on its left half, blue on its right.
Future<ui.Image> _wide() {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 200, 100), Paint()..color = const Color(0xFFFF0000))
    ..drawRect(const Rect.fromLTWH(200, 0, 200, 100), Paint()..color = const Color(0xFF0000FF));
  return recorder.endRecording().toImage(400, 100);
}

void main() {
  test('a section is a square within the picture, and stays there however far it is moved', () {
    const middle = SquareSection();
    expect(middle.of(400, 100), (left: 150.0, top: 0.0, side: 100.0));
    expect(middle.moved(9, 9, width: 400, height: 100).of(400, 100), (left: 300.0, top: 0.0, side: 100.0));
    expect(middle.moved(-9, 0, width: 400, height: 100).of(400, 100).left, 0);
    expect(middle.zoomed(99).zoom, SquareSection.closest);
    expect(middle.keeping(whole: true).of(400, 100), (left: 0.0, top: -150.0, side: 400.0));
  });

  testWidgets('what is stored is the square that was set; a whole logo keeps clear room beside it', (tester) async {
    await tester.runAsync(() async {
      final wide = await _wide();
      final source = (await wide.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      Future<(int, int, Color)> stored(SquareSection section, int x, int y) async {
        final kept = await pictureOf(await emblemPngOf(source, section: section));
        final raw = (await kept.toByteData())!, at = (y * kept.width + x) * 4;
        return (
          kept.width,
          kept.height,
          Color.fromARGB(raw.getUint8(at + 3), raw.getUint8(at), raw.getUint8(at + 1), raw.getUint8(at + 2)),
        );
      }

      expect(await stored(const SquareSection(x: 0), 50, 50), (100, 100, const Color(0xFFFF0000)));
      expect(await stored(const SquareSection(x: 1), 50, 50), (100, 100, const Color(0xFF0000FF)));
      final fitted = await stored(const SquareSection(whole: true), 200, 10);
      expect((fitted.$1, fitted.$2, fitted.$3.a), (400, 400, 0.0));
    });
  });

  testWidgets('the square follows the mouse and the keys, and rests while the whole picture is shown', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final wide = (await tester.runAsync(_wide))!;
    var section = const SquareSection();
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: StatefulBuilder(
              builder: (context, setState) => PictureSectionField(
                picture: wide,
                section: section,
                onChange: (change) => setState(() => section = change(section)),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final square = find.byKey(const ValueKey('picture-section-square'));
    await tester.drag(square, const Offset(120, 0));
    await tester.pump();
    expect(section.of(400, 100).left, 100, reason: 'half a square to the right shows half a square more of the left');
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pump();
    expect(section.of(400, 100).left, closeTo(105, 0.01));
    await tester.sendKeyEvent(LogicalKeyboardKey.equal);
    await tester.pump();
    expect(section.zoom, 1.25);
    await tester.tap(find.byKey(const ValueKey('picture-section-whole')));
    await tester.pump();
    final whole = section;
    await tester.drag(square, const Offset(60, 0));
    await tester.pump();
    expect(section, same(whole));
    expect(tester.takeException(), isNull);
  });
}
