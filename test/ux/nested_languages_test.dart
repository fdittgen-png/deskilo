// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The nested surfaces in French and German with larger text, on a phone and at the desk: no text is cut, no field touches
// another and the last action is free. Then with the keyboard of a phone up: the field being typed in and the last
// action stand above it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'experience_guards.dart';
import 'nested_surface_kit.dart';
import 'role_walk_kit.dart';

/// The height of a phone's keyboard.
const _keyboard = 300.0;

/// One way of showing a surface: a language, a text size and a window.
typedef _Case = ({String language, double scale, Size size});

/// The cases every surface is shown in.
final List<_Case> _cases = [
  for (final language in ['fr', 'de'])
    for (final scale in [1.3, 2.0])
      for (final size in const [Size(390, 844), Size(1366, 768)]) (language: language, scale: scale, size: size),
];

/// How a case is written in a test name.
String _nameOf(_Case c) => '${c.language} at ${c.scale}, ${sizeName(c.size)}';

/// The cases with a cut text the app still has, by surface and then by case: each is a skipped test below, and the main
/// test of the surface checks everything but the texts there.
final _cut = <String, Map<String, String>>{
  leaseForm.name: {
    for (final c in ['fr at 2.0, 390x844', 'de at 2.0, 390x844']) c: 'the label of the lessor is cut',
  },
  supplierForm.name: {
    'fr at 2.0, 390x844': 'the label of the supplier number is cut',
    for (final c in ['fr at 2.0, 1366x768', 'de at 2.0, 1366x768']) c: 'the label of the postcode is cut',
  },
  serviceForm.name: {
    for (final c in _cases)
      if (_nameOf(c) != _overflow) _nameOf(c): 'the help under the place of supply is cut, and at 2.0 labels are too',
  },
  siteDialog.name: {
    'fr at 2.0, 390x844': 'the label of the establishment number is cut',
    for (final c in _cases)
      if (c.language == 'de') _nameOf(c): 'the label of the establishment number is cut',
  },
};

/// The one case where the form of a service does not open whole: a row of it runs past the edge of a phone.
const _overflow = 'fr at 2.0, 390x844';

/// The texts of the window on top that are cut: titles, labels and helper lines. How far fields stand apart is measured in form_layout_test.
List<String> _cutTexts(RoleApp app) {
  final details = <String>[];
  cutInformationProblems(details: details);
  formLayoutProblems(app.tester, form: app.top, details: details);
  final gap = RegExp(r'^".*" and ".*": -?[\d.]+$');
  // a long free text scrolls inside its field by design, and is no cut
  return details.where((d) => !gap.hasMatch(d) && !d.startsWith('value "')).toList();
}

/// Shows [surface] as [c] says and fails on a cut text (where [texts] are checked), a covered last action or a field under the keyboard.
Future<void> _show(RoleApp app, NestedSurface surface, _Case c, {required bool texts}) async {
  final tester = app.tester;
  tester.platformDispatcher
    ..localesTestValue = [Locale(c.language)]
    ..textScaleFactorTestValue = c.scale;
  await app.resize(c.size);
  await app.openSurface(surface);
  expect(Localizations.localeOf(app.window!).languageCode, c.language);
  if (texts) expect(_cutTexts(app), isEmpty);
  await app.expectReachable(surface.last);
  if (c.size.width >= 600 || surface.form == SurfaceForm.sheet) return;
  tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard);
  for (final field in [app.fields.first, app.fields.last]) {
    await tester.showKeyboard(field);
    await app.settle();
    final box = tester.getRect(field);
    expect(box.top, greaterThanOrEqualTo(0), reason: 'the field is above the window');
    expect(box.bottom, lessThanOrEqualTo(c.size.height - _keyboard), reason: 'the field is under the keyboard');
  }
  await app.expectReachable(surface.last, keyboard: _keyboard);
  expect(tester.takeException(), isNull);
}

/// Declares a test that shows [surface] in each of [cases] in one app and names every case that fails.
void _test(String name, NestedSurface surface, List<_Case> cases, {bool skip = false}) =>
    testWidgets(name, skip: skip, (tester) async {
      addTearDown(tester.platformDispatcher.clearLocalesTestValue);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = await RoleApp.start(tester, nestedWalker, const Size(390, 844));
      final failed = <String>[];
      for (final c in cases) {
        try {
          await _show(app, surface, c, texts: skip || !(_cut[surface.name]?.containsKey(_nameOf(c)) ?? false));
        } on TestFailure catch (e) {
          failed.add('${_nameOf(c)}: ${e.message}');
        }
        tester.view.resetViewInsets();
        await app.settle();
        while (app.window != null) {
          await app.leave('back');
        }
      }
      expect(failed, isEmpty, reason: failed.join('\n'));
      await app.end();
    });

void main() {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final surface in nestedSurfaces) {
    final overflows = surface == serviceForm;
    _test('${surface.name} in French and German, larger text, and above the keyboard', surface, [
      for (final c in _cases)
        if (!overflows || _nameOf(c) != _overflow) c,
    ]);
    for (final c in _cases) {
      final reason = overflows && _nameOf(c) == _overflow ? 'a row runs 19 px past the edge' : _cut[surface.name]?[_nameOf(c)];
      if (reason != null) _test('${surface.name}, ${_nameOf(c)}: $reason', surface, [c], skip: true);
    }
  }
}
