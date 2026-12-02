// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4418 -- the choices a BI visual's saved design names are the ones the
// model accepts, and a value this app does not know reads as the default.

import 'package:deskilo/features/workspace/domain/bi_report_visual.dart';
import 'package:deskilo/features/workspace/domain/bi_visual_choice.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('bi visual choice', () {
    test('every accepted value has a named choice, and no other', () {
      expect({for (final v in BiVisualSort.values) v.wire}, BiReportVisual.sorts);
      expect({for (final v in BiVisualFormat.values) v.wire}, BiReportVisual.formats);
      expect({for (final v in BiVisualInteraction.values) v.wire}, BiReportVisual.interactions);
      expect({for (final v in BiVisualPalette.values) v.wire}, BiVisualStyle.palettes);
      expect({for (final v in BiVisualAxis.values) v.wire}, BiVisualStyle.axes);
    });

    test('a value this app does not know reads as the default', () {
      expect(BiVisualSort.fromWire('random'), BiVisualSort.natural);
      expect(BiVisualFormat.fromWire(null), BiVisualFormat.auto);
      expect(BiVisualPalette.fromWire('neon'), BiVisualPalette.standard);
      expect(BiVisualAxis.fromWire('log'), BiVisualAxis.zero);
      expect(BiVisualInteraction.fromWire('drill'), BiVisualInteraction.none);
      expect(BiVisualSort.fromWire('value_desc'), BiVisualSort.valueDesc);
    });
  });
}
