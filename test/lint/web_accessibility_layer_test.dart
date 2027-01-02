// SPDX-License-Identifier: AGPL-3.0-or-later
//
// With a screen reader on, the web page lays an element over each control and writes its name into it. A name longer
// than its control must end at the box of the element, or a click on the control below it opens the wrong page.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the accessibility layer cuts each control at its own box', () {
    final page = File('web/index.html').readAsStringSync();
    final rule = RegExp(r'flt-semantics\[role="button"\][^{]*\{([^}]*)\}').firstMatch(page);
    expect(rule, isNotNull, reason: 'web/index.html has a rule for the buttons of the accessibility layer');
    expect(rule!.group(0), contains('flt-semantics[role="link"]'));
    expect(rule.group(1), contains('overflow: hidden'));
  });
}
