// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3545 step A -- the screenshot sheet. Run with
//   ME_SHEET=1 flutter test test/ux/me_sheet_test.dart
// It renders every screen of test/ux/me_screens.dart in every state at 390 px,
// light and dark, with Roboto loaded (the font the app bundles) into
// build/me_sheet/<screen>--<state>--<width>-<theme>.png and prints the folder.
// ME_SHEET_ONLY=<start of an id>,... takes those screens, ME_SHEET_SIZES=390x844,1440x900 the windows,
// ME_SHEET_THEMES=light,dark the themes, ME_SHEET_TEXT=1.3 the size of the text, ME_SHEET_OUT another folder. The
// sheet is attached to a PR (before/after), never committed as a golden. Without
// ME_SHEET the test does nothing, so the suite stays fast.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'me_reached_states.dart';
import 'me_screens.dart';

/// The Material icon font of the Flutter SDK running the test, found by
/// walking up from the tester executable; null when it is not there (the
/// sheet then shows empty squares for icons).
File? _materialIcons() {
  var dir = File(Platform.resolvedExecutable).parent;
  for (var i = 0; i < 8; i++) {
    final f = File('${dir.path}/material_fonts/MaterialIcons-Regular.otf');
    if (f.existsSync()) return f;
    final g = File('${dir.path}/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (g.existsSync()) return g;
    dir = dir.parent;
  }
  return null;
}

Future<void> _loadRoboto() async {
  final icons = _materialIcons();
  if (icons != null) {
    final iconLoader = FontLoader('MaterialIcons')
      ..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())));
    await iconLoader.load();
  }
  final loader = FontLoader('Roboto')
    ..addFont(rootBundle.load('assets/fonts/Roboto-Regular.ttf'))
    ..addFont(rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
  await loader.load();
}

void main() {
  final asked = Platform.environment;
  final enabled = asked['ME_SHEET'] == '1';
  final only = asked['ME_SHEET_ONLY']?.split(',');
  final themes = asked['ME_SHEET_THEMES']?.split(',') ?? const ['light', 'dark'];
  final text = double.parse(asked['ME_SHEET_TEXT'] ?? '1');
  final sizes = [
    for (final size in (asked['ME_SHEET_SIZES'] ?? '390x844').split(','))
      Size(double.parse(size.split('x').first), double.parse(size.split('x').last)),
  ];
  testWidgets('render the Me screens to build/me_sheet', (tester) async {
    await _loadRoboto();
    final out = Directory(asked['ME_SHEET_OUT'] ?? 'build/me_sheet')..createSync(recursive: true);
    tester.platformDispatcher.textScaleFactorTestValue = text;
    for (final screen in [...meScreens, ...meReachedScreens]) {
      if (only != null && !only.any(screen.id.startsWith)) continue;
      for (final state in screen.states.entries) {
        for (final (theme, size) in [for (final theme in themes) for (final size in sizes) (theme, size)]) {
          tester.platformDispatcher.platformBrightnessTestValue =
              theme == 'dark' ? Brightness.dark : Brightness.light;
          await pumpMeScreen(tester, screen, state.value(), size: size);
          // the window as it stands, with what lies over the page
          final window = tester.binding.renderViews.first.debugLayer! as OffsetLayer;
          final image = await tester.runAsync(() => window.toImage(Offset.zero & size));
          final bytes = await tester.runAsync(
            () => image!.toByteData(format: ui.ImageByteFormat.png),
          );
          final name =
              '${screen.id}--${state.key}--${size.width.toInt()}-$theme.png'.replaceAll(' ', '-');
          File('${out.path}/$name').writeAsBytesSync(bytes!.buffer.asUint8List());
        }
      }
    }
    tester.platformDispatcher.clearAllTestValues();
    debugPrint('me sheet: ${out.path}');
    expect(out.listSync(), isNotEmpty);
  }, skip: !enabled);
}
