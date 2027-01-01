// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The headings of the invoicing home's customer list stay whole: at each window width, at the normal and at twice the
// text size, in English and in German, no heading is broken inside a word, cut or drawn over its neighbour. A window
// too narrow for the table lists the customers as lines, without headings.
import 'package:deskilo/app/router.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;
import '../../ux/experience_guards.dart' show loadRealFonts;

final _header = find.byWidgetPredicate((w) => w.runtimeType.toString().startsWith('RecordsHeader<'));

/// Whether [paragraph] draws every word of its text on one line and within its own box.
bool _whole(RenderParagraph paragraph) {
  final text = paragraph.text.toPlainText();
  if (paragraph.didExceedMaxLines) return false;
  for (final word in RegExp(r'\S+').allMatches(text)) {
    final boxes = paragraph.getBoxesForSelection(TextSelection(baseOffset: word.start, extentOffset: word.end));
    if (boxes.map((b) => b.top).toSet().length != 1) return false;
    if (boxes.any((b) => b.right > paragraph.size.width + 0.5 || b.bottom > paragraph.size.height + 0.5)) return false;
  }
  return true;
}

void main() {
  // the table measures its values: in the app's font, as at a desk
  setUpAll(loadRealFonts);

  for (final locale in const [Locale('en'), Locale('de')]) {
    for (final scale in const [1.0, 2.0]) {
      for (final width in const [390.0, 834.0, 1024.0, 1440.0]) {
        testWidgets('$locale, $width px, text ${scale}x: every heading is whole', (tester) async {
          tester.platformDispatcher
            ..localeTestValue = locale
            ..localesTestValue = [locale];
          addTearDown(tester.platformDispatcher.clearAllTestValues);
          await pumpDemo(tester, openHub: false, size: Size(width, 1000));
          ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go('/invoices');
          await tester.pumpAndSettle();
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          for (var i = 0; i < 30; i++) {
            await tester.pump(const Duration(milliseconds: 200));
          }
          final headings = [
            for (final e in find.descendant(of: _header, matching: find.byType(RichText)).evaluate())
              if (e.renderObject case final RenderParagraph p when RegExp(r'\w{2}').hasMatch(p.text.toPlainText())) p,
          ];
          if (width < 1024) {
            expect(headings, isEmpty, reason: 'a narrow window lists the customers as lines');
            expect(find.byKey(const ValueKey('invoicing-list')), findsOneWidget);
            return;
          }
          // at twice the text size the least needed column may give way, whole, to the others
          expect(headings.length, greaterThanOrEqualTo(4));
          for (final (i, heading) in headings.indexed) {
            final text = heading.text.toPlainText();
            expect(_whole(heading), isTrue, reason: '"$text" is broken or cut');
            final right = heading.localToGlobal(Offset(heading.size.width, 0)).dx;
            if (i + 1 < headings.length) {
              expect(right, lessThan(headings[i + 1].localToGlobal(Offset.zero).dx), reason: '"$text" and its neighbour');
            } else {
              expect(right, lessThanOrEqualTo(width), reason: '"$text" leaves the window');
            }
          }
        });
      }
    }
  }
}
